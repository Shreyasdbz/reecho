import ReechoCore
import SwiftUI

struct MemoPlaybackBar: View {
    let studio: StudioModel

    var body: some View {
        HStack(spacing: 12) {
            Button {
                studio.togglePlayback()
            } label: {
                Image(systemName: studio.playing ? "pause.fill" : "play.fill")
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.bordered).buttonBorderShape(.circle)
            .accessibilityLabel(studio.playing ? "Pause Recording" : "Play Recording")
            .help(studio.playing ? "Pause recording" : "Play recording")
            .keyboardShortcut(.space, modifiers: [])
            .disabled(studio.loadingAudio)
            if studio.loadingAudio {
                ProgressView("Opening audio…").controlSize(.small)
            } else if studio.duration > 0 {
                TimelineView(.animation(minimumInterval: 0.2, paused: !studio.playing)) { _ in
                    VStack(spacing: 3) {
                        Slider(value: Binding(get: { studio.playhead }, set: studio.seek), in: 0...studio.duration) {
                            Text("Playback position")
                        }
                        .labelsHidden().accessibilityValue(clock(studio.playhead))
                        HStack {
                            Text(clock(studio.playhead))
                            Spacer()
                            Text(clock(studio.duration))
                        }
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
            } else {
                Text("Play recording").foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func clock(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
    }
}

/// Use the player's clock for highlighting so pause and scrub follow the same position as the audio.
struct PassageReader: View {
    let studio: StudioModel
    let entry: MemoEntry
    let passages: [MemoPassage]
    let original: String
    let scroll: ScrollViewProxy
    @Environment(\.undoManager) private var undo
    @State private var renaming: RenameSpeaker?
    @State private var name = ""
    @State private var renameError: String?
    @FocusState private var nameFocused: Bool

    private struct RenameSpeaker: Identifiable {
        let id: Int
        let recording: UUID
        let snapshot: [MeetingTurn]
    }

    var body: some View {
        let turns = studio.speakerTurns ?? []
        let showsSpeakers = studio.speakerTurns != nil || entry.memo.meetingOrigin != nil
        let labels = MeetingTurn.passageSpeakers(for: passages, turns: turns)
        let names = MeetingTurn.displayNames(in: turns)
        Group {
            if studio.readAloud.passage != nil || studio.playing || studio.playhead > 0 || showsSpeakers {
                timedPassages(labels, names: names, snapshot: turns, showsSpeakers: showsSpeakers)
            } else {
                Text(original).lineSpacing(4).textSelection(.enabled)
            }
        }
        .sheet(item: $renaming) { speaker in
            VStack(alignment: .leading, spacing: 12) {
                Text("Rename Speaker").font(.headline)
                TextField("Name", text: $name).focused($nameFocused)
                Text(
                    "This name applies to every passage by this speaker in this recording. Leave it blank to use the speaker number."
                )
                .font(.callout).foregroundStyle(.secondary)
                if let renameError { Text(renameError).font(.callout) }
                HStack {
                    Spacer()
                    Button("Cancel") { renaming = nil }.keyboardShortcut(.cancelAction)
                    Button("Save") {
                        if studio.editSpeaker(
                            .rename(speaker.id, name), recording: speaker.recording,
                            replacing: speaker.snapshot, undo: undo
                        ) {
                            renaming = nil
                        } else {
                            renameError = studio.notice ?? "The recording is no longer available for editing."
                        }
                    }.keyboardShortcut(.defaultAction)
                }
            }
            .padding(20).frame(width: 360)
            .onAppear { nameFocused = true }
        }
    }

    private func timedPassages(
        _ labels: [MeetingTurn.PassageSpeaker?], names: [Int: String], snapshot: [MeetingTurn], showsSpeakers: Bool
    ) -> some View {
        TimelineView(.animation(minimumInterval: 0.15, paused: !studio.playing)) { _ in
            let position = studio.playhead
            let current =
                studio.readAloud.passage
                ?? ((studio.playing || position > 0) ? passages.firstIndex { $0.contains(position) } : nil)
            LazyVStack(alignment: .leading, spacing: 8) {
                ForEach(passages.indices, id: \.self) { index in
                    let passage = passages[index]
                    let active = current == index
                    if showsSpeakers {
                        let speaker = labels[index]
                        let label =
                            speaker.map { $0.isCorrection ? $0.name : "\($0.name) · estimate" }
                            ?? "Unknown Speaker"
                        Menu {
                            speakerActions(speaker, at: index, names: names, snapshot: snapshot)
                        } label: {
                            Text(label)
                        }
                        .menuStyle(.borderlessButton).fixedSize()
                        .font(.caption).foregroundStyle(.secondary)
                        .help("Correct the speaker for this passage")
                        .contextMenu { speakerActions(speaker, at: index, names: names, snapshot: snapshot) }
                        .disabled(studio.isBusy || studio.readingText)
                    }
                    Text(passage.text).textSelection(.enabled)
                        .padding(4)
                        .background(
                            active ? Color.accentColor.opacity(0.18) : .clear,
                            in: RoundedRectangle(cornerRadius: 4)
                        )
                        .accessibilityValue(active ? "Current passage" : "")
                        .id(index)
                }
            }.onChange(of: current, initial: true) { _, index in
                if let index { scroll.scrollTo(index, anchor: .center) }
            }
        }
    }

    @ViewBuilder private func speakerActions(
        _ speaker: MeetingTurn.PassageSpeaker?, at index: Int, names: [Int: String], snapshot: [MeetingTurn]
    ) -> some View {
        let others = names.keys.sorted().filter { $0 != speaker?.number }
        if let speaker {
            Button("Rename Speaker…") {
                name = MeetingTurn.speakerNames(in: snapshot)[speaker.number] ?? ""
                renameError = nil
                renaming = RenameSpeaker(id: speaker.number, recording: entry.id, snapshot: snapshot)
            }
            if !others.isEmpty {
                Menu("Merge into…") {
                    ForEach(others, id: \.self) { number in
                        Button(choice(number, names: names)) {
                            apply(.merge(speaker.number, number), snapshot: snapshot)
                        }
                    }
                }
            }
            Divider()
        }
        Menu("Change Speaker") {
            ForEach(others, id: \.self) { number in
                Button(choice(number, names: names)) {
                    apply(.change(index, passages[index], number), snapshot: snapshot)
                }
            }
            if !others.isEmpty { Divider() }
            Button("New Speaker") { apply(.change(index, passages[index], nil), snapshot: snapshot) }
        }
    }

    private func choice(_ number: Int, names: [Int: String]) -> String {
        let fallback = "Speaker \(number)"
        guard let name = names[number], name != fallback else { return fallback }
        return "\(name) · \(fallback)"
    }

    private func apply(_ edit: StudioModel.SpeakerEdit, snapshot: [MeetingTurn]) {
        studio.editSpeaker(edit, recording: entry.id, replacing: snapshot, undo: undo)
    }
}
