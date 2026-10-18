
import SwiftUI
import AVFoundation
import UserNotifications

// MARK: - Activity Model

struct SchoolActivity: Identifiable, Codable, Sendable {
    var id = UUID()
    var name: String
    var emoji: String
    var time: Date
    var location: String
    var instruction: String

    var formattedTime: String {
        time.formatted(
            date: .abbreviated,
            time: .shortened
        )
    }
}

// MARK: - Main Screen

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase

    @State private var activities: [SchoolActivity] = []
    @State private var showingAddActivity = false
    @State private var reminderStatus = ""

    // This controls which activity screen is open.
    @State private var navigationPath: [UUID] = []

    private let storageKey = "savedSchoolActivities"

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ScrollView {
                VStack(spacing: 10) {

                    Text("Activities")
                        .font(.headline)

                    ForEach(
                        activities.sorted { $0.time < $1.time }
                    ) { activity in

                        NavigationLink(value: activity.id) {
                            HStack {
                                Text(activity.emoji)
                                    .font(.title2)

                                VStack(alignment: .leading) {
                                    Text(activity.name)
                                        .font(.headline)

                                    Text(activity.formattedTime)
                                        .font(.caption2)
                                }

                                Spacer()
                            }
                        }
                    }

                    Button("➕ Add Activity") {
                        showingAddActivity = true
                    }
                    .buttonStyle(.borderedProminent)

                    Button("🔔 Set Reminders") {
                        for activity in activities {
                            ReminderManager.schedule(for: activity)
                        }

                        reminderStatus = "Reminders requested"
                    }

                    Button("Test 15s") {
                        if let activity = activities.first {
                            ReminderManager.test(for: activity)
                            reminderStatus = "Test requested"
                        }
                    }

                    Text(reminderStatus)
                        .font(.caption2)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 4)
            }

            // Opens the correct details screen.
            .navigationDestination(for: UUID.self) { id in
                if let activity = activities.first(
                    where: { $0.id == id }
                ) {
                    ActivityDetailView(activity: activity)
                } else {
                    Text("Activity not found")
                }
            }

            .sheet(isPresented: $showingAddActivity) {
                AddActivityView { newActivity in
                    activities.append(newActivity)
                    saveActivities()

                    ReminderManager.schedule(for: newActivity)
                }
            }

            .onAppear {
                loadActivities()
                openPendingActivity()
            }

            // Handle notification taps while the app is active.
            .onReceive(
                NotificationCenter.default.publisher(
                    for: .openSchoolActivity
                )
            ) { _ in
                openPendingActivity()
            }

            // Also handle returning to the app.
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    openPendingActivity()
                }
            }
        }
    }

    // MARK: - Notification Navigation

    private func openPendingActivity() {
        guard let idString = UserDefaults.standard.string(
            forKey: "pendingActivityID"
        ),
        let id = UUID(uuidString: idString)
        else {
            return
        }

        // Only navigate if we have the matching activity.
        guard activities.contains(where: { $0.id == id }) else {
            return
        }

        // Close any old activity and open the tapped one.
        navigationPath = [id]

        // Clear the pending request so it doesn't repeat.
        UserDefaults.standard.removeObject(
            forKey: "pendingActivityID"
        )
    }

    // MARK: - Local Storage

    private func saveActivities() {
        if let data = try? JSONEncoder().encode(activities) {
            UserDefaults.standard.set(
                data,
                forKey: storageKey
            )
        }
    }

    private func loadActivities() {
        if let data = UserDefaults.standard.data(
            forKey: storageKey
        ),
        let saved = try? JSONDecoder().decode(
            [SchoolActivity].self,
            from: data
        ) {
            activities = saved
            return
        }

        // Examples shown only on first launch.
        activities = [
            SchoolActivity(
                name: "Math",
                emoji: "📚",
                time: Date().addingTimeInterval(600),
                location: "Room 204",
                instruction: "Open your math worksheet."
            ),

            SchoolActivity(
                name: "Study Hall",
                emoji: "📖",
                time: Date().addingTimeInterval(1800),
                location: "Room 105",
                instruction: "Open your assignment document."
            ),

            SchoolActivity(
                name: "Biology",
                emoji: "🧪",
                time: Date().addingTimeInterval(3600),
                location: "Science Lab",
                instruction: "Bring your lab notebook."
            )
        ]

        saveActivities()
    }
}

// MARK: - Create an Activity

struct AddActivityView: View {
    @Environment(\.dismiss) private var dismiss

    let onSave: (SchoolActivity) -> Void

    @State private var name = ""
    @State private var emoji = "📚"
    @State private var time = Date().addingTimeInterval(600)
    @State private var location = ""
    @State private var instruction = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {

                Text("New Activity")
                    .font(.headline)

                TextField("Name", text: $name)

                TextField("Emoji", text: $emoji)

                DatePicker(
                    "Date & Time",
                    selection: $time,
                    displayedComponents: [.date, .hourAndMinute]
                )

                TextField("Location", text: $location)

                TextField(
                    "Instructions",
                    text: $instruction
                )

                Button("Save Activity") {
                    let activity = SchoolActivity(
                        name: name.trimmingCharacters(
                            in: .whitespacesAndNewlines
                        ),
                        emoji: emoji,
                        time: time,
                        location: location,
                        instruction: instruction
                    )

                    onSave(activity)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(
                    name.trimmingCharacters(
                        in: .whitespacesAndNewlines
                    ).isEmpty || time <= Date()
                )
            }
            .padding(.horizontal, 4)
        }
    }
}

// MARK: - Activity Details

struct ActivityDetailView: View {
    let activity: SchoolActivity

    @State private var speechSynthesizer =
        AVSpeechSynthesizer()

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {

                Text(activity.emoji)
                    .font(.system(size: 35))

                Text(activity.name)
                    .font(.headline)

                Text(activity.formattedTime)
                    .font(.caption)

                Text("📍 \(activity.location)")
                    .font(.headline)
                    .multilineTextAlignment(.center)

                Text(activity.instruction)
                    .font(.caption)
                    .multilineTextAlignment(.center)

                Button("🔊 Read") {
                    speak()
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private func speak() {
        speechSynthesizer.stopSpeaking(at: .immediate)

        let message = AVSpeechUtterance(
            string: """
            \(activity.name).
            \(activity.location).
            \(activity.instruction)
            """
        )

        message.voice = AVSpeechSynthesisVoice(
            language: "en-CA"
        )

        message.rate = 0.5
        speechSynthesizer.speak(message)
    }
}

// MARK: - Notification Scheduling

enum ReminderManager {

    static func schedule(for activity: SchoolActivity) {
        let reminderTime = activity.time.addingTimeInterval(-300)
        let delay = reminderTime.timeIntervalSinceNow

        guard delay > 1 else { return }

        requestPermission {
            let content = UNMutableNotificationContent()

            content.title = "\(activity.emoji) \(activity.name)"
            content.body =
                "\(activity.formattedTime) - \(activity.location)"
            content.sound = .default

            // IMPORTANT: Attach the activity's unique ID.
            content.userInfo = [
                "activityID": activity.id.uuidString
            ]

            let trigger = UNTimeIntervalNotificationTrigger(
                timeInterval: delay,
                repeats: false
            )

            let request = UNNotificationRequest(
                identifier: activity.id.uuidString,
                content: content,
                trigger: trigger
            )

            UNUserNotificationCenter.current().add(request)
        }
    }

    static func test(for activity: SchoolActivity) {
        requestPermission {
            let content = UNMutableNotificationContent()

            content.title = "\(activity.emoji) \(activity.name)"
            content.body = activity.location
            content.sound = .default

            // Same ID for test notifications.
            content.userInfo = [
                "activityID": activity.id.uuidString
            ]

            let trigger = UNTimeIntervalNotificationTrigger(
                timeInterval: 15,
                repeats: false
            )

            let request = UNNotificationRequest(
                identifier: UUID().uuidString,
                content: content,
                trigger: trigger
            )

            UNUserNotificationCenter.current().add(request)
        }
    }

    private static func requestPermission(
        completion: @escaping @Sendable () -> Void
    ) {
        UNUserNotificationCenter.current()
            .requestAuthorization(
                options: [.alert, .sound, .badge]
            ) { granted, error in

                guard granted, error == nil else {
                    return
                }

                completion()
            }
    }
}

#Preview {
    ContentView()
}
