import SwiftUI
import UserNotifications
import WatchKit

struct ReminderNotificationView: View {
    let emoji: String
    let name: String
    let time: String
    let location: String

    var body: some View {
        VStack(spacing: 8) {
            Text(emoji)
                .font(.system(size: 68))
                .accessibilityLabel("Activity icon")
            Text(name)
                .font(.title2.bold())
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            Text(time)
                .font(.headline)
            if !location.isEmpty {
                Label(location, systemImage: "mappin.and.ellipse")
                    .font(.headline)
                    .multilineTextAlignment(.center)
            }
            Text("Tap to open")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}

final class ReminderNotificationController: WKUserNotificationHostingController<ReminderNotificationView> {
    private var emoji = "📅"
    private var name = "School activity"
    private var time = ""
    private var location = ""

    override var body: ReminderNotificationView {
        ReminderNotificationView(emoji: emoji, name: name, time: time, location: location)
    }

    override func didReceive(_ notification: UNNotification) {
        let info = notification.request.content.userInfo
        emoji = info["activityEmoji"] as? String ?? "📅"
        name = info["activityName"] as? String ?? notification.request.content.title
        time = info["activityTime"] as? String ?? ""
        location = info["activityLocation"] as? String ?? ""
    }
}
