
import Foundation
import UserNotifications

extension Notification.Name {
    static let openSchoolActivity =
        Notification.Name("openSchoolActivity")
}

final class WatchNotificationDelegate:
    NSObject, UNUserNotificationCenterDelegate,
    @unchecked Sendable {

    static let shared = WatchNotificationDelegate()

    // Called when the user taps a notification.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {

        guard response.actionIdentifier ==
                UNNotificationDefaultActionIdentifier else {
            return
        }

        guard let activityID = response.notification
            .request.content.userInfo["activityID"] as? String
        else {
            return
        }

        await MainActor.run {
            // Save it in case the app is still launching.
            UserDefaults.standard.set(
                activityID,
                forKey: "pendingActivityID"
            )

            // Tell the active screen to navigate.
            NotificationCenter.default.post(
                name: .openSchoolActivity,
                object: activityID
            )
        }
    }
}
