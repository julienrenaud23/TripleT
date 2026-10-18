import SwiftUI
import UserNotifications
@main
struct SchoolAssistantWatchApp: App {
    init() {
        UNUserNotificationCenter.current().delegate =
            WatchNotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        WKNotificationScene(
            controller: ReminderNotificationController.self,
            category: ReminderManager.notificationCategory
        )
    }
}
