import SwiftUI
import UserNotifications
import WatchKit

struct ReminderNotificationView: View {
    let emoji: String
    let imageName: String
    let name: String
    let time: String

    var body: some View {
        VStack(spacing: 6) {
            if let image = ImageSync.image(at: ImageSync.shared.fileURL(named: imageName)) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 78, height: 78)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .accessibilityHidden(true)
            } else {
                Text(emoji)
                    .font(.system(size: 68))
                    .accessibilityHidden(true)
            }
            Text(name)
                .font(.system(size: 26, weight: .heavy))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            Text(time)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(.yellow)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}

final class ReminderNotificationController: WKUserNotificationHostingController<ReminderNotificationView> {
    private var emoji = "📅"
    private var imageName = ""
    private var name = "School activity"
    private var time = ""

    override var body: ReminderNotificationView {
        ReminderNotificationView(emoji: emoji, imageName: imageName, name: name, time: time)
    }

    override func didReceive(_ notification: UNNotification) {
        let info = notification.request.content.userInfo
        emoji = info["activityEmoji"] as? String ?? "📅"
        imageName = info["activityImage"] as? String ?? ""
        name = info["activityName"] as? String ?? notification.request.content.title
        time = info["activityTime"] as? String ?? ""
    }
}
