import AVFoundation
import SwiftUI

/// What the student sees after opening a reminder. Each page fits on a 40mm screen.
/// Page 1: big photo or icon, name, time, voice button (1 tap to hear it).
/// Page 2: where to go, then one step at a time with a big Next button.
struct ReminderSwipeView: View {
    let activity: SchoolActivity
    var isPreview = false
    let onDone: () -> Void

    @State private var selectedPage = 0
    @State private var stepIndex = 0
    @State private var speaker = SpeechController()

    private var steps: [String] { activity.steps }
    private var isLastStep: Bool { steps.isEmpty || stepIndex >= steps.count - 1 }

    var body: some View {
        TabView(selection: $selectedPage) {
            // Page 1: what and when. Low vision: biggest photo, white text, no gray.
            VStack(spacing: 2) {
                ActivityIcon(activity: activity, size: 92)
                Text(activity.name)
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                HStack(spacing: 8) {
                    Text(activity.time, style: .time)
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(.yellow)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    speakButton { "\(activity.name). \(activity.location)" }
                        .accessibilityIdentifier("readTitle")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .tag(0)

            // Page 2: where, then one step at a time.
            VStack(spacing: 4) {
                if !activity.location.isEmpty {
                    Text("📍 \(activity.location)")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.yellow)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Group {
                    if steps.isEmpty {
                        Text(activity.name)
                    } else {
                        Text(steps[stepIndex])
                    }
                }
                .font(.system(size: 30, weight: .heavy))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.55)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .id(stepIndex)
                .accessibilityIdentifier("currentStep")
                HStack(spacing: 6) {
                    speakButton { steps.isEmpty ? activity.name : steps[stepIndex] }
                    if isLastStep {
                        Button {
                            speaker.stop()
                            onDone()
                        } label: {
                            Text(isPreview ? "Exit" : "✓ Done")
                                .font(.system(size: 22, weight: .heavy))
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .tint(.green)
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("doneButton")
                    } else {
                        Button {
                            speaker.stop()
                            stepIndex += 1
                        } label: {
                            Text("Next ▶")
                                .font(.system(size: 22, weight: .heavy))
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .tint(.blue)
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("nextStep")
                    }
                }
            }
            .padding(.horizontal, 2)
            .padding(.bottom, 2)
            .tag(1)
        }
        .tabViewStyle(.page)
        .navigationBarBackButtonHidden(!isPreview)
        .onDisappear { speaker.stop() }
    }

    private func speakButton(_ text: @escaping () -> String) -> some View {
        Button {
            speaker.speak(text())
        } label: {
            Image(systemName: "speaker.wave.2.fill")
                .font(.system(size: 22, weight: .bold))
                .frame(minHeight: 44)
        }
        .frame(width: 52)
        .accessibilityLabel("Read")
    }
}

final class SpeechController {
    private let synthesizer = AVSpeechSynthesizer()

    func speak(_ text: String) {
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        // Female voice, as the client asked. Falls back to the default English voice.
        utterance.voice = AVSpeechSynthesisVoice.speechVoices().first { $0.name == "Samantha" }
            ?? AVSpeechSynthesisVoice(language: "en-CA")
        utterance.rate = 0.5
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }
}
