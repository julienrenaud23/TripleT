import SwiftUI
import UserNotifications
// Preserve existing activity storage keys for backward compatibility.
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
    case preview(UUID)
    case manage(UUID)
}

private struct ActivityEditorPresentation: Identifiable {
    let id = UUID()
    let existing: SchoolActivity?
}

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var activities: [SchoolActivity] = []
    @State private var completedIDs: Set<UUID> = []
    @State private var navigationPath: [WatchRoute] = []
    @State private var editorPresentation: ActivityEditorPresentation?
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
                            ReminderSwipeView(activity: activity) {
                                finish(activity)
                            }
                            .navigationBarBackButtonHidden(true)
                        } else {
                            Text("Activity unavailable")
                        }
                    case .preview(let id):
                        if let activity = activities.first(where: { $0.id == id }) {
                            ReminderSwipeView(activity: activity, isPreview: true) {
                                // Preview never marks the activity as finished.
                                // Return directly to this activity's management screen.
                                navigationPath = [.manage(id)]
                            }
                        } else {
                            Text("Activity unavailable")
                        }
                    case .manage(let id):
                        if let activity = activities.first(where: { $0.id == id }) {
                            AdminActivityView(
                                activity: activity,
                                isCompleted: completedIDs.contains(id),
                                onOpen: { navigationPath.append(.preview(id)) },
                                onEdit: { beginEditing(activity) },
                                onDelete: { delete(activity) },
                                onReset: { resetCompletion(activity) }
                            )
                        } else {
                            Text("Activity unavailable")
                        }
                    }
                }
                .sheet(item: $editorPresentation) { presentation in
                    ActivityEditorView(existing: presentation.existing) { updatedActivity in
                        upsert(updatedActivity)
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
                    editorPresentation = ActivityEditorPresentation(existing: nil)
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
        editorPresentation = ActivityEditorPresentation(existing: activity)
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
        let now = Date()
        let upcoming = sortedActivities.filter {
            !completedIDs.contains($0.id) && $0.time.addingTimeInterval(-300) > now.addingTimeInterval(1)
        }
        guard !upcoming.isEmpty else {
            status = "No future reminders to schedule"
            return
        }
        ReminderManager.scheduleUpcoming(upcoming) { message in
            status = message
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
            let saved = try? JSONDecoder().decode([SchoolActivity].self, from: data)
        {
            activities = saved
            return
        }
        activities = [
            SchoolActivity(
                name: "Math", emoji: "📚",
                time: Date().addingTimeInterval(3600),
                location: "Room 204", instruction: "Open math worksheet."),
            SchoolActivity(
                name: "Study Hall", emoji: "📖",
                time: Date().addingTimeInterval(7200),
                location: "Room 105",
                instruction: "Open assignment\nWatch video\nComplete quiz"),
        ]
        saveActivities()
    }

    private func openPendingNotification() {
        guard let idString = UserDefaults.standard.string(forKey: "pendingSchoolActivityID"),
            let id = UUID(uuidString: idString)
        else { return }
        guard activities.contains(where: { $0.id == id }) else {
            UserDefaults.standard.removeObject(forKey: "pendingSchoolActivityID")
            return
        }
        editorPresentation = nil
        showDoneConfirmation = false
        // From notification: SKIP admin, show a focused child screen.
        navigationPath = [.reminder(id)]
        ReminderManager.cancelFollowUps(id: id)
        UserDefaults.standard.removeObject(forKey: "pendingSchoolActivityID")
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
            Button("Cancel", role: .cancel) {}
        }
    }
}

// The editor stays in one sheet. Native picker dismissal cannot pop another screen.
struct ActivityEditorView: View {
    private enum EditorPage {
        case form, name, icon, date, time
    }

    @Environment(\.dismiss) private var dismiss
    let existing: SchoolActivity?
    let onSave: (SchoolActivity) -> Void
    @State private var page: EditorPage = .form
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
        let steps = existing?.steps ?? []
        _step1 = State(initialValue: steps.indices.contains(0) ? steps[0] : "")
        _step2 = State(initialValue: steps.indices.contains(1) ? steps[1] : "")
        _step3 = State(initialValue: steps.count > 2 ? steps.dropFirst(2).joined(separator: ", ") : "")
    }

    var body: some View {
        Group {
            switch page {
            case .form:
                activityForm
            case .name:
                nameSelection
            case .icon:
                iconSelection
            case .date:
                dateSelection
            case .time:
                timeSelection
            }
        }
    }

    private var activityForm: some View {
        ScrollView {
            VStack(spacing: 10) {
                Text(existing == nil ? "New Activity" : "Edit Activity")
                    .font(.headline)
                if existing == nil {
                    TextField("Name", text: $name)
                } else {
                    Button {
                        page = .name
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Name").font(.caption)
                            Text(name.isEmpty ? "Tap to set name" : name)
                                .font(.headline)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                Button {
                    page = .icon
                } label: {
                    HStack {
                        Text("Icon")
                        Spacer()
                        Text(emoji).font(.system(size: 32))
                    }
                }
                Button {
                    page = .date
                } label: {
                    HStack {
                        Text("Date")
                        Spacer()
                        Text(time.formatted(date: .abbreviated, time: .omitted))
                            .font(.caption)
                    }
                }
                Button {
                    page = .time
                } label: {
                    HStack {
                        Text("Time")
                        Spacer()
                        Text(time.formatted(date: .omitted, time: .shortened))
                            .font(.caption)
                    }
                }
                TextField("Location", text: $location)
                Text("Instructions (optional)").font(.caption)
                TextField("Step 1", text: $step1)
                TextField("Step 2", text: $step2)
                TextField("Step 3", text: $step3)
                Button("Save Activity") { save() }
                    .buttonStyle(.borderedProminent)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, 4)
        }
    }

    private var nameSelection: some View {
        ScrollView {
            VStack(spacing: 10) {
                Text("Edit Name").font(.headline)
                TextField("Activity name", text: $name)
                Button("Done") { page = .form }
                    .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 4)
        }
    }

    private var iconSelection: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("Choose Icon").font(.headline)
                iconChoice("📚", "Class")
                iconChoice("📖", "Study")
                iconChoice("🧪", "Lab")
                iconChoice("📝", "Homework")
                iconChoice("✏️", "Writing")
                iconChoice("🔢", "Math")
                iconChoice("💻", "Computer")
                iconChoice("🎨", "Art")
                iconChoice("🎵", "Music")
                iconChoice("🏀", "Sports")
                iconChoice("🏫", "School")
                iconChoice("👩‍🏫", "Teacher")
                iconChoice("📍", "Location")
                iconChoice("🏠", "Home")
                iconChoice("🚌", "Bus")
                iconChoice("🍎", "Lunch")
                iconChoice("🥪", "Snack")
                iconChoice("💧", "Water")
                iconChoice("⏰", "Reminder")
                iconChoice("✅", "Task")
                iconChoice("🧩", "Activity")
                iconChoice("🌳", "Outside")
                iconChoice("🩺", "Appointment")
                iconChoice("📅", "Other")
                Button("Done") { page = .form }
                    .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 4)
        }
    }

    private var dateSelection: some View {
        VStack(spacing: 10) {
            Text("Choose Date").font(.headline)
            DatePicker("Date", selection: $time, displayedComponents: .date)
            Button("Done") { page = .form }
                .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 4)
    }

    private var timeSelection: some View {
        VStack(spacing: 10) {
            Text("Choose Time").font(.headline)
            DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
            Button("Done") { page = .form }
                .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 4)
    }

    private func iconChoice(_ symbol: String, _ title: String) -> some View {
        Button {
            emoji = symbol
            page = .form
        } label: {
            HStack {
                Text(symbol).font(.system(size: 34))
                Text(title)
                Spacer()
                if emoji == symbol {
                    Image(systemName: "checkmark")
                }
            }
        }
        .buttonStyle(.bordered)
    }

    private func save() {
        let instruction = [step1, step2, step3]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        onSave(SchoolActivity(
            id: existing?.id ?? UUID(),
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            emoji: emoji,
            time: time,
            location: location.trimmingCharacters(in: .whitespacesAndNewlines),
            instruction: instruction
        ))
        dismiss()
    }
}

enum ReminderManager {
    static let notificationCategory = "schoolActivityReminder"
    private static let interval: TimeInterval = 30
    private static let followUpCount = 30 // 15 minutes, not unlimited.
    private static let testFollowUpCount = 10 // 5-minute test.

    // Queue future activities, not just the first unfinished activity.
    // Reserve notification slots for follow-ups to the next activity.
    static func scheduleUpcoming(
        _ activities: [SchoolActivity],
        status: @escaping @MainActor @Sendable (String) -> Void
    ) {
        let upcoming = Array(activities.prefix(20))
        guard !upcoming.isEmpty else {
            status("No future reminders to schedule")
            return
        }
        requestPermission { granted in
            guard granted else {
                Task { @MainActor in status("Notifications not allowed") }
                return
            }
            let center = UNUserNotificationCenter.current()
            for (index, activity) in upcoming.enumerated() {
                let delay = activity.time.addingTimeInterval(-300).timeIntervalSinceNow
                guard delay > 1 else { continue }
                let request = makeRequest(
                    for: activity, identifier: activity.id.uuidString, delay: delay
                )
                center.add(request) { error in
                    if let error {
                        Task { @MainActor in
                            status("Reminder failed: \(error.localizedDescription)")
                        }
                    }
                }
                if index == 0 {
                    scheduleFollowUps(for: activity, firstDelay: delay, count: followUpCount)
                }
            }
            Task { @MainActor in
                status("Queued reminders for \(upcoming.count) future activities")
            }
        }
    }

    static func schedule(
        for activity: SchoolActivity,
        status: @escaping @MainActor @Sendable (String) -> Void
    ) {
        let delay = activity.time.addingTimeInterval(-300).timeIntervalSinceNow
        guard delay > 1 else {
            status("Reminder time has passed")
            return
        }
        requestPermission { granted in
            guard granted else {
                Task { @MainActor in status("Notifications not allowed") }
                return
            }
            let request = makeRequest(for: activity, identifier: activity.id.uuidString, delay: delay)
            UNUserNotificationCenter.current().add(request) { error in
                if error == nil {
                    scheduleFollowUps(for: activity, firstDelay: delay, count: followUpCount)
                }
                Task { @MainActor in
                    status(error.map { "Reminder failed: \($0.localizedDescription)" } ?? "Reminder queued")
                }
            }
        }
    }

    static func test(
        for activity: SchoolActivity,
        status: @escaping @MainActor @Sendable (String) -> Void
    ) {
        requestPermission { granted in
            guard granted else {
                Task { @MainActor in status("Notifications not allowed") }
                return
            }
            // Remove earlier test follow-ups for this activity.
            cancelFollowUps(id: activity.id)
            let request = makeRequest(
                for: activity, identifier: activity.id.uuidString + "-test", delay: 15
            )
            UNUserNotificationCenter.current().add(request) { error in
                if error == nil {
                    scheduleFollowUps(for: activity, firstDelay: 15, count: testFollowUpCount)
                }
                Task { @MainActor in
                    status(error.map { "Test failed: \($0.localizedDescription)" } ?? "15-second test queued")
                }
            }
        }
    }

    private static func requestPermission(completion: @escaping @Sendable (Bool) -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) {
            granted, error in
            completion(granted && error == nil)
        }
    }

    private static func makeRequest(
        for activity: SchoolActivity, identifier: String, delay: TimeInterval
    ) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "\(activity.emoji) \(activity.name)"
        content.body = "\(activity.formattedTime) · \(activity.location)"
        content.sound = .default
        content.categoryIdentifier = notificationCategory
        content.userInfo = [
            "activityID": activity.id.uuidString,
            "activityName": activity.name,
            "activityEmoji": activity.emoji,
            "activityTime": activity.time.formatted(date: .omitted, time: .shortened),
            "activityLocation": activity.location
        ]
        return UNNotificationRequest(
            identifier: identifier,
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
        )
    }

    private static func followUpIDs(id: UUID) -> [String] {
        (1...followUpCount).map { "\(id.uuidString)-followup-\($0)" }
    }

    private static func scheduleFollowUps(
        for activity: SchoolActivity, firstDelay: TimeInterval, count: Int
    ) {
        for number in 1...count {
            let request = makeRequest(
                for: activity,
                identifier: "\(activity.id.uuidString)-followup-\(number)",
                delay: firstDelay + Double(number) * interval
            )
            UNUserNotificationCenter.current().add(request)
        }
    }

    static func cancelFollowUps(id: UUID) {
        let ids = followUpIDs(id: id)
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    static func cancel(id: UUID) {
        cancelFollowUps(id: id)
        let ids = [id.uuidString, id.uuidString + "-test"]
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }
}

#Preview {
    ContentView()
}
