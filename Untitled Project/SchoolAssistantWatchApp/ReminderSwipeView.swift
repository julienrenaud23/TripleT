import AVFoundation
import SwiftUI

struct ReminderSwipeView: View {
    let activity: SchoolActivity
    var isPreview = false
    let onDone: () -> Void

    @State private var selectedPage = 0
    @State private var speaker = SpeechController()

    var body: some View {
        TabView(selection: $selectedPage) {
            VStack(spacing: 10) {
                Text(activity.emoji)
                    .font(.system(size: 150))
                Text(activity.name)
                    .font(.system(size: 27, weight: .bold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                Text(activity.time, style: .time)
                    .font(.headline)
                    .foregroundStyle(.secondary)
                Text("Swipe ←")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .tag(0)

            ScrollView {
                VStack(spacing: 10) {
                    Text("📍 \(activity.location.isEmpty ? "No location" : activity.location)")
                        .font(.headline)
                        .multilineTextAlignment(.center)
                    if !activity.steps.isEmpty {
                        Text(activity.steps.joined(separator: "\n"))
                            .font(.body)
                            .multilineTextAlignment(.center)
                    }
                    Button("🔊 Read") {
                        speaker.speak("\(activity.name). \(activity.location). \(activity.instruction)")
                    }
                    .buttonStyle(.borderedProminent)
                    Button(isPreview ? "Exit Preview" : "✓ Done") {
                        speaker.stop()
                        onDone()
                    }
                    .tint(.green)
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity)
            }
            .tag(1)
        }
        .tabViewStyle(.page)
        .navigationBarBackButtonHidden(!isPreview)
        .onDisappear { speaker.stop() }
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
