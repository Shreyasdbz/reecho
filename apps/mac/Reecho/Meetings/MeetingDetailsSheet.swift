// Notes remain distinct from what was said. Speaker estimates can be inspected against the recording.
import ReechoCore
import ReechoParakeet
import SwiftUI

struct MeetingDetailsSheet: View {
    let entry: MemoEntry
    let studio: StudioModel
    @Environment(\.dismiss) private var dismiss
    @State private var store: MemoStore?
    @State private var original = ""
    @State private var notes = ""
    @State private var turns: [MeetingTurn]?
    @State private var loadedTurns = false
    @State private var tab = "Notes"
    @State private var busy = false
    @State private var message: String?
    @State private var renaming: MeetingTurn?
    @State private var speakerName = ""
    @State private var confirmRecheck = false
    @State private var discard = false
    @State private var task: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(entry.memo.displayTitle).font(.title2).lineLimit(2).accessibilityAddTraits(.isHeader)
            Picker("View", selection: $tab) {
                Text("Notes").tag("Notes")
                Text("Speaker estimates").tag("Speakers")
            }.pickerStyle(.segmented)
            if tab == "Notes" {
                TextEditor(text: $notes).font(.body).padding(Spacing.sm)
                    .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityLabel("Private meeting notes").disabled(store == nil || busy)
                Text("Notes are saved with this recording. Assistant access does not include notes.")
                    .font(.caption).foregroundStyle(.secondary)
            } else if busy {
                ProgressView("Checking the recording…")
                Spacer()
            } else if let turns {
                if turns.isEmpty { Text("No distinct speaker turns found.").foregroundStyle(.secondary) }
                if !turns.isEmpty {
                    Menu("Rename Speaker…") {
                        let numbers = Set(turns.map(\.speaker)).sorted()
                        let names = MeetingTurn.speakerNames(in: turns)
                        ForEach(numbers, id: \.self) { number in
                            Button(names[number].map { "Speaker \(number) · \($0)" } ?? "Speaker \(number)") {
                                speakerName = names[number] ?? ""
                                renaming = turns.first { $0.speaker == number }
                            }
                        }
                    }.fixedSize()
                }
                List(Array(turns.enumerated()), id: \.offset) { _, turn in
                    Button {
                        studio.seek(to: turn.start)
                        close()
                    } label: {
                        LabeledContent(turn.displayName) {
                            Text(Duration.seconds(turn.start).formatted(.time(pattern: .minuteSecond)))
                        }
                    }.disabled(notes != original)
                }
            } else {
                Text(
                    "Reecho marks a memo as a meeting when it detects two voices. Speaker numbers apply to this recording. Similar voices and people talking over each other can be hard to separate."
                )
                Spacer()
            }
            if tab == "Speakers" && !busy {
                Text(
                    "Uses \(ByteCountFormatter.string(fromByteCount: MeetingSpeakerModel.manifest.totalByteCount, countStyle: .file)) of on-device models. Downloads them on first use."
                )
                .font(.caption).foregroundStyle(.secondary)
            }
            if let message { Text(message).textSelection(.enabled).font(.callout) }
            HStack {
                Button("Close") { close() }.keyboardShortcut(.cancelAction).disabled(busy && tab == "Notes")
                Spacer()
                if tab == "Speakers" && !busy {
                    Button(turns == nil ? "Find Speaker Turns…" : "Recheck Speakers…") {
                        if turns == nil {
                            analyze()
                        } else {
                            confirmRecheck = true
                        }
                    }
                    .disabled(!loadedTurns)
                    .help("Checks this recording on your Mac. Downloads speaker models on first use.")
                } else if tab == "Notes" {
                    ShareLink(item: original, subject: Text(entry.memo.displayTitle)) {
                        Label("Share Saved Notes", systemImage: "square.and.arrow.up")
                    }
                    .help("Share a copy of the last saved notes")
                    .disabled(original.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || busy)
                    Button("Save Notes") { save() }.keyboardShortcut(.defaultAction)
                        .disabled(original == notes || busy || store == nil)
                }
            }
        }.padding(20).frame(minWidth: 380, idealWidth: 450, minHeight: 340)
            .interactiveDismissDisabled(notes != original || busy)
            .task {
                do {
                    let store = try studio.store()
                    let saved = try await Task.detached { try store.meetingNotes(entry.id) }.value
                    notes = saved
                    original = saved
                    self.store = store
                    turns = try await Task.detached { try store.speakerTurns(entry.id) }.value
                    loadedTurns = true
                } catch { message = error.localizedDescription }
            }
            .alert(
                "Rename Speaker \(renaming?.speaker ?? 0)",
                isPresented: Binding(
                    get: { renaming != nil }, set: { if !$0 { renaming = nil } }
                ), presenting: renaming
            ) { speaker in
                TextField("Name", text: $speakerName)
                Button("Cancel", role: .cancel) {}
                Button("Save") { rename(speaker.speaker) }
            } message: { _ in
                Text("This name applies to this recording. Leave it blank to use the speaker number.")
            }
            .confirmationDialog("Recheck speaker turns?", isPresented: $confirmRecheck) {
                Button("Recheck Speakers") { analyze() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(
                    "This replaces speaker turns and passage assignments. Names stay only with speakers whose turns match exactly."
                )
            }
            .onDisappear { task?.cancel() }
            .confirmationDialog("Discard unsaved notes?", isPresented: $discard) {
                Button("Discard Edits", role: .destructive) { dismiss() }
                Button("Keep Editing", role: .cancel) {}
            }
    }

    private func close() { if notes == original { dismiss() } else { discard = true } }

    private func save() {
        guard let store else { return }
        let (text, previous) = (notes, original)
        busy = true
        Task {
            defer { busy = false }
            do {
                try await Task.detached { try store.saveMeetingNotes(text, replacing: previous, for: entry.id) }.value
                original = text
                message = "Notes saved."
                studio.refresh()
            } catch { message = error.localizedDescription }
        }
    }

    private func rename(_ number: Int) {
        guard let store, let snapshot = turns else { return }
        let name = speakerName
        let id = entry.id
        busy = true
        message = nil
        Task {
            defer { busy = false }
            do {
                turns = try await Task.detached {
                    try store.renameSpeaker(number, to: name, in: id, replacing: snapshot)
                }.value
                studio.refresh()
            } catch { message = error.localizedDescription }
        }
    }

    private func analyze() {
        guard loadedTurns, let store else { return }
        busy = true
        message = nil
        let entry = entry
        task = Task {
            defer { busy = false }
            do {
                turns = try await MeetingSpeakerModel.analyze(entry: entry, store: store, replacing: turns)
                studio.refresh()
            } catch is CancellationError {} catch { message = error.localizedDescription }
        }
    }
}
