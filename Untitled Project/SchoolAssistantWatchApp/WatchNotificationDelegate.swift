import Foundation
import UserNotifications
extension Notification.Name {
    static let openSchoolActivity = Notification.Name("openSchoolActivity")
}
final class WatchNotificationDelegate: NSObject, UNUserNotificationCenterDelegate,
    @unchecked Sendable
{
    static let shared = WatchNotificationDelegate()
    // Show a notification even when the app is already open.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        return [.banner, .sound, .list]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
            let id = response.notification.request.content.userInfo["activityID"] as? String
        else {
            return
        }
        if let uuid = UUID(uuidString: id) {
            ReminderManager.cancelFollowUps(id: uuid)
        }
        await MainActor.run {
            UserDefaults.standard.set(id, forKey: "pendingSchoolActivityID")
            NotificationCenter.default.post(name: .openSchoolActivity, object: nil)
        }
    }
}
