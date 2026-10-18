import SwiftUI
import AVFoundation
import UserNotifications

// V2.3: Keeps the data format and storage keys from V2.2.
struct SchoolActivity: Identifiable, Codable, Sendable {
    var id = UUID()
    var name: String
    var emoji: String
    var time: Date
    var location: String
    var instruction: String

    var formattedTime: String {
        time.formatted(date: .abbreviated, time: .shortened)
    }

    var steps: [String] {
        instruction.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

// All navigation uses the same stack. Admin is the normal launch destination.
private enum WatchRoute: Hashable {
    case reminder(UUID)
    case manage(UUID)
}

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var activities: [SchoolActivity] = []
    @State private var completedIDs: Set<UUID> = []
    @State private var navigationPath: [WatchRoute] = []
    @State private var showingEditor = false
    @State private var editingActivity: SchoolActivity?
    @State private var status = ""
    @State private var hasLoaded = false
    @State private var showDoneConfirmation = false

    private let storageKey = "savedSchoolActivities"
    private let completedKey = "completedSchoolActivityIDs"

    private var sortedActivities: [SchoolActivity] {
        activities.sorted { $0.time < $1.time }
    }

    private var nextUnfinished: SchoolActivity? {
        sortedActivities.first {
            !completedIDs.contains($0.id) && $0.time >= Date().addingTimeInterval(-900)
        }
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            adminHome
                .overlay {
                    if showDoneConfirmation {
                        doneConfirmation
                    }
                }
                .navigationDestination(for: WatchRoute.self) { route in
                    switch route {
                    case .reminder(let id):
                        if let activity = activities.first(where: { $0.id == id }) {
                            ReminderActivityView(activity: activity) {
                                finish(activity)
                            }
                            .navigationBarBackButtonHidden(true)
                        } else {
                            Text("Activity unavailable")
                        }
                    case .manage(let id):
                        if let activity = activities.first(where: { $0.id == id }) {
                            AdminActivityView(
                                activity: activity,
                                isCompleted: completedIDs.contains(id),
                                onOpen: { navigationPath.append(.reminder(id)) },
                                onEdit: { beginEditing(activity) },
                                onDelete: { delete(activity) },
                                onReset: { resetCompletion(activity) }
                            )
                        } else {
                            Text("Activity unavailable")
                        }
                    }
                }
                .sheet(isPresented: $showingEditor) {
                    ActivityEditorView(existing: editingActivity) { newActivity in
                        upsert(newActivity)
                    }
                }
                .onAppear {
                    if !hasLoaded {
                        loadActivities()
                        hasLoaded = true
                        scheduleNextReminder()
                    }
                    openPendingNotification()
                }
                .onReceive(NotificationCenter.default.publisher(for: .openSchoolActivity)) { _ in
                    openPendingNotification()
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        openPendingNotification()
                    } else if phase == .background {
                        // A later normal launch returns to management.
                        showDoneConfirmation = false
                    }
                }
        }
    }

    // After Done, keep admin controls hidden behind this acknowledgement.
    private var doneConfirmation: some View {
        VStack(spacing: 12) {
            Text("✓ Done")
                .font(.title2.bold())
                .foregroundStyle(.green)
            if let next = nextUnfinished {
                Text("Next")
                    .font(.caption)
                Text("\(next.emoji) \(next.name)")
                    .font(.headline)
                    .multilineTextAlignment(.center)
            } else {
                Text("All done")
                    .font(.headline)
            }
            Text("Press the Crown to exit")
                .font(.caption2)
                .multilineTextAlignment(.center)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
    }

    // ONLY shown when the user opens the app normally.
    private var adminHome: some View {
        ScrollView {
            VStack(spacing: 10) {
                Text("Manage Activities")
                    .font(.headline)

                Button("+ Add Activity") {
                    editingActivity = nil
                    showingEditor = true
                }
                .buttonStyle(.borderedProminent)

                if sortedActivities.isEmpty {
                    Text("No activities yet")
                        .font(.caption)
                }

                ForEach(sortedActivities) { activity in
                    NavigationLink(value: WatchRoute.manage(activity.id)) {
                        HStack(spacing: 6) {
                            Text(activity.emoji)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(activity.name)
                                    .font(.headline)
                                    .lineLimit(2)
                                Text(activity.formattedTime)
                                    .font(.caption2)
                            }
                            if completedIDs.contains(activity.id) {
                                Text("✓").foregroundStyle(.green)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                // Admin-only testing controls.
                Button("Test Reminder (15s)") {
                    if let activity = nextUnfinished ?? sortedActivities.first {
                        ReminderManager.test(for: activity) { value in status = value }
                    } else {
                        status = "Add an activity first"
                    }
                }
                .font(.caption)

                Button("Check Reminders") {
                    UNUserNotificationCenter.current()
                        .getPendingNotificationRequests { requests in
                            Task { @MainActor in
                                status = "\(requests.count) pending notifications"
                            }
                        }
                }
                .font(.caption2)

                if !status.isEmpty {
                    Text(status)
                        .font(.caption2)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 3)
        }
    }

    private func beginEditing(_ activity: SchoolActivity) {
        editingActivity = activity
        showingEditor = true
    }

    private func upsert(_ updated: SchoolActivity) {
        if let index = activities.firstIndex(where: { $0.id == updated.id }) {
            activities[index] = updated
        } else {
            activities.append(updated)
        }
        completedIDs.remove(updated.id)
        saveActivities()
        saveCompleted()
        scheduleNextReminder()
    }

    private func delete(_ activity: SchoolActivity) {
        ReminderManager.cancel(id: activity.id)
        activities.removeAll { $0.id == activity.id }
        completedIDs.remove(activity.id)
        saveActivities()
        saveCompleted()
        navigationPath = []
        scheduleNextReminder()
    }

    private func resetCompletion(_ activity: SchoolActivity) {
        completedIDs.remove(activity.id)
        saveCompleted()
        navigationPath = []
        scheduleNextReminder()
    }

    private func finish(_ activity: SchoolActivity) {
        completedIDs.insert(activity.id)
        saveCompleted()
        ReminderManager.cancel(id: activity.id)
        navigationPath = []
        scheduleNextReminder()
        showDoneConfirmation = true
        // Stay on a child-facing confirmation instead of showing admin immediately.
        // The notification route is intentionally consumed, so future manual launches
        // normally show Manage Activities.
        if let next = nextUnfinished {
            status = "Completed. Next: \(next.name)"
        } else {
            status = "Activity completed"
        }
    }

    private func scheduleNextReminder() {
        for activity in activities {
            ReminderManager.cancel(id: activity.id)
        }
        guard let next = nextUnfinished else { return }
        ReminderManager.schedule(for: next) { message in
            status = "Next: \(next.name). \(message)"
        }
    }

    private func saveActivities() {
        guard let data = try? JSONEncoder().encode(activities) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }

    private func saveCompleted() {
        UserDefaults.standard.set(completedIDs.map(\.uuidString), forKey: completedKey)
    }

    private func loadActivities() {
        completedIDs = Set(
            (UserDefaults.standard.stringArray(forKey: completedKey) ?? [])
                .compactMap(UUID.init(uuidString:))
        )
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let saved = try? JSONDecoder().decode([SchoolActivity].self, from: data) {
            activities = saved
            return
        }
        activities = [
            SchoolActivity(name: "Math", emoji: "📚",
                           time: Date().addingTimeInterval(3600),
                           location: "Room 204", instruction: "Open math worksheet."),
            SchoolActivity(name: "Study Hall", emoji: "📖",
                           time: Date().addingTimeInterval(7200),
                           location: "Room 105",
                           instruction: "Open assignment\nWatch video\nComplete quiz")
        ]
        saveActivities()
    }

    private func openPendingNotification() {
        guard let idString = UserDefaults.standard.string(forKey: "pendingSchoolActivityID"),
              let id = UUID(uuidString: idString) else { return }
        guard activities.contains(where: { $0.id == id }) else {
            UserDefaults.standard.removeObject(forKey: "pendingSchoolActivityID")
            return
        }
        showingEditor = false
        showDoneConfirmation = false
        // From notification: SKIP admin, show a focused child screen.
        navigationPath = [.reminder(id)]
        ReminderManager.cancelFollowUps(id: id)
        UserDefaults.standard.removeObject(forKey: "pendingSchoolActivityID")
    }
}

// Notification mode: absolutely no admin controls.
struct ReminderActivityView: View {
    let activity: SchoolActivity
    let onDone: () -> Void
    @State private var showingInstructions = false
    @State private var speaker = SpeechController()

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text(activity.emoji).font(.system(size: 36))
                Text(activity.name)
                    .font(.title3.bold())
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                Text(activity.time, style: .time).font(.caption)
                Text("📍 \(activity.location.isEmpty ? "No room" : activity.location)")
                    .font(.headline)
                    .multilineTextAlignment(.center)

                Button("🔊 Read / Steps") {
                    showingInstructions = true
                }
                .buttonStyle(.borderedProminent)

                Button("✓ Done") {
                    speaker.stop()
                    onDone()
                }
                .tint(.green)
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity)
        }
        .navigationDestination(isPresented: $showingInstructions) {
            InstructionStepsView(
                activity: activity,
                onDone: onDone
            )
        }
        .onDisappear { speaker.stop() }
    }
}

// Done here is a BUTTON and finishes the activity, even on the last step.
struct InstructionStepsView: View {
    let activity: SchoolActivity
    let onDone: () -> Void
    @State private var stepIndex = 0
    @State private var speaker = SpeechController()

    private var allSteps: [String] {
        activity.steps.isEmpty ? ["No extra instructions"] : activity.steps
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("STEP \(stepIndex + 1) / \(allSteps.count)")
                    .font(.caption2.bold())
                    .foregroundStyle(.cyan)
                Text(allSteps[stepIndex])
                    .font(.headline)
                    .multilineTextAlignment(.center)

                Button("🔊 Read") {
                    speaker.speak(allSteps[stepIndex])
                }
                .buttonStyle(.borderedProminent)

                if stepIndex < allSteps.count - 1 {
                    Button("Next Step →") {
                        speaker.stop()
                        stepIndex += 1
                    }
                }

                Button("✓ Done Activity") {
                    speaker.stop()
                    onDone()
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
            }
        }
        .onDisappear { speaker.stop() }
    }
}

// Only visible from the ADMIN list, never from a notification.
struct AdminActivityView: View {
    let activity: SchoolActivity
    let isCompleted: Bool
    let onOpen: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onReset: () -> Void
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            VStack(spacing: 9) {
                Text(activity.emoji).font(.title)
                Text(activity.name).font(.headline)
                Text(activity.formattedTime).font(.caption)
                Text("📍 \(activity.location)").font(.caption)

                Button("Preview Reminder") { onOpen() }
                Button("Edit Activity") { onEdit() }
                if isCompleted {
                    Button("Mark Unfinished") { onReset() }
                }
                Button("Delete Activity", role: .destructive) {
                    confirmDelete = true
                }
            }
        }
        .confirmationDialog(
            "Delete this activity?", isPresented: $confirmDelete
        ) {
            Button("Delete Activity", role: .destructive) { onDelete() }
            Button("Cancel", role: .cancel) { }
        }
    }
}

final class SpeechController {
    private let synthesizer = AVSpeechSynthesizer()

    func speak(_ text: String) {
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-CA")
        utterance.rate = 0.5
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }
}

struct ActivityEditorView: View {
    @Environment(\.dismiss) private var dismiss
    let existing: SchoolActivity?
    let onSave: (SchoolActivity) -> Void

    @State private var name: String
    @State private var emoji: String
    @State private var time: Date
    @State private var location: String
    @State private var step1: String
    @State private var step2: String
    @State private var step3: String

    init(existing: SchoolActivity?, onSave: @escaping (SchoolActivity) -> Void) {
        self.existing = existing
        self.onSave = onSave
        _name = State(initialValue: existing?.name ?? "")
        _emoji = State(initialValue: existing?.emoji ?? "📚")
        _time = State(initialValue: existing?.time ?? Date().addingTimeInterval(900))
        _location = State(initialValue: existing?.location ?? "")
        let oldSteps = existing?.steps ?? []
        _step1 = State(initialValue: oldSteps.indices.contains(0) ? oldSteps[0] : "")
        _step2 = State(initialValue: oldSteps.indices.contains(1) ? oldSteps[1] : "")
        _step3 = State(initialValue: oldSteps.count > 2 ? oldSteps.dropFirst(2).joined(separator: ", ") : "")
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 9) {
                Text(existing == nil ? "New Activity" : "Edit Activity")
                    .font(.headline)
                TextField("Name", text: $name)
                Picker("Icon", selection: $emoji) {
                    Text("📚 Class").tag("📚")
                    Text("📖 Study").tag("📖")
                    Text("🧪 Lab").tag("🧪")
                    Text("📅 Other").tag("📅")
                }
                DatePicker("Date & Time", selection: $time,
                           displayedComponents: [.date, .hourAndMinute])
                TextField("Location", text: $location)
                Text("Instructions (optional)").font(.caption)
                TextField("Step 1", text: $step1)
                TextField("Step 2", text: $step2)
                TextField("Step 3", text: $step3)

                Button("Save") {
                    let instruction = [step1, step2, step3]
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                        .joined(separator: "\n")
                    onSave(SchoolActivity(
                        id: existing?.id ?? UUID(),
                        name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                        emoji: emoji, time: time,
                        location: location.trimmingCharacters(in: .whitespacesAndNewlines),
                        instruction: instruction
                    ))
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }
}

// One pending scheduled reminder for the next unfinished activity, plus a
// single follow-up. Pending reminders are canceled when Done is tapped.
enum ReminderManager {
    static func schedule(
        for activity: SchoolActivity,
        status: @escaping @MainActor @Sendable (String) -> Void
    ) {
        let reminderDate = activity.time.addingTimeInterval(-300)
        let delay = reminderDate.timeIntervalSinceNow
        // Avoid re-alerting on every app reopen after the original due time.
        guard delay > 1 else {
            status("Reminder time has passed")
            return
        }

        UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
                guard granted && error == nil else {
                    Task { @MainActor in status("Notifications not allowed") }
                    return
                }
                let content = UNMutableNotificationContent()
                content.title = "\(activity.emoji) \(activity.name)"
                content.body = "\(activity.formattedTime) · \(activity.location)"
                content.sound = .default
                content.userInfo = ["activityID": activity.id.uuidString]
                let request = UNNotificationRequest(
                    identifier: activity.id.uuidString,
                    content: content,
                    trigger: UNTimeIntervalNotificationTrigger(
                        timeInterval: delay, repeats: false
                    )
                )
                UNUserNotificationCenter.current().add(request) { error in
                    if error == nil {
                        scheduleFollowUp(for: activity, delay: delay + 120)
                    }
                    Task { @MainActor in
                        if let error = error {
                            status("Reminder failed: \(error.localizedDescription)")
                        } else {
                            status("Reminder queued")
                        }
                    }
                }
            }
    }

    static func test(
        for activity: SchoolActivity,
        status: @escaping @MainActor @Sendable (String) -> Void
    ) {
        UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
                guard granted && error == nil else {
                    Task { @MainActor in status("Notifications not allowed") }
                    return
                }
                let content = UNMutableNotificationContent()
                content.title = "\(activity.emoji) \(activity.name)"
                content.body = activity.location
                content.sound = .default
                content.userInfo = ["activityID": activity.id.uuidString]
                let request = UNNotificationRequest(
                    identifier: UUID().uuidString,
                    content: content,
                    trigger: UNTimeIntervalNotificationTrigger(
                        timeInterval: 15, repeats: false
                    )
                )
                UNUserNotificationCenter.current().add(request) { error in
                    Task { @MainActor in
                        if let error = error {
                            status("Test failed: \(error.localizedDescription)")
                        } else {
                            status("15-second test queued")
                        }
                    }
                }
            }
    }

    private static func scheduleFollowUp(for activity: SchoolActivity, delay: TimeInterval) {
        let content = UNMutableNotificationContent()
        content.title = "🔔 \(activity.name)"
        content.body = "Reminder: \(activity.location)"
        content.sound = .default
        content.userInfo = ["activityID": activity.id.uuidString]
        let request = UNNotificationRequest(
            identifier: activity.id.uuidString + "-followup-1",
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(
                timeInterval: delay, repeats: false
            )
        )
        UNUserNotificationCenter.current().add(request)
    }

    static func cancelFollowUps(id: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [id.uuidString + "-followup-1"]
        )
    }

    static func cancel(id: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [id.uuidString, id.uuidString + "-followup-1"]
        )
    }
}

#Preview {
    ContentView()
}
