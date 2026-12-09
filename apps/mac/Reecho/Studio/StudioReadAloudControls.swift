// Presents the Studio speech transport and the VoiceOver alternative.
import ReechoCore
import SwiftUI

struct StudioReadAloudControls: View {
    let studio: StudioModel
    let content: StudioReadAloud.Content
    let settings: ReechoSettings

    var body: some View {
        let reader = studio.readAloud
        let subject = content == .transcript ? "Transcript" : "Summary"
        HStack(spacing: Spacing.sm) {
            if reader.content == content {
                Button(reader.paused ? "Resume" : "Pause", systemImage: reader.paused ? "play" : "pause") {
                    reader.pauseOrResume()
                }
                .accessibilityLabel(reader.paused ? "Resume Reading \(subject)" : "Pause Reading \(subject)")
                Button("Stop", systemImage: "stop") { reader.stop() }
                    .accessibilityLabel("Stop Reading \(subject)")
            } else {
                Button("Read Aloud", systemImage: "speaker.wave.2") {
                    studio.startReading(content, settings: settings)
                }
                .accessibilityLabel("Read \(subject) Aloud")
                .disabled(!studio.canReadAloud(content))
                .help(
                    reader.voiceOverEnabled ? StudioReadAloud.voiceOverHelp : "Read the \(subject.lowercased()) aloud")
            }
            if reader.voiceOverEnabled {
                Text(StudioReadAloud.voiceOverHelp).font(.caption).foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }
}
