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
    @State private var tab = "Notes"
    @State private var busy = false
    @State private var message: String?
    @State private var discard = false
    @State private var task: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(entry.memo.displayTitle).font(.headline).lineLimit(2)
            Picker("View", selection: $tab) {
                Text("Notes").tag("Notes")
                Text("Speaker estimates").tag("Speakers")
            }.pickerStyle(.segmented)
            if tab == "Notes" {
                TextEditor(text: $notes).font(.body).border(.separator)
                    .accessibilityLabel("Private meeting notes").disabled(store == nil || busy)
                Text("Saved with this recording. Notes are private to your library.").font(.caption)
            } else if let turns {
                if turns.isEmpty { Text("No distinct speaker turns found.").foregroundStyle(.secondary) }
                List(Array(turns.enumerated()), id: \.offset) { _, turn in
                    Button {
                        studio.seek(to: turn.start)
                        close()
                    } label: {
                        LabeledContent("Speaker \(turn.speaker)") {
                            Text(Duration.seconds(turn.start).formatted(.time(pattern: .minuteSecond)))
                        }
                    }.disabled(notes != original)
                }
            } else {
                Text(
                    "Reecho marks a memo as a meeting when it detects two voices. Speaker numbers apply to this recording. Similar voices and people talking over each other can be hard to separate."
                )
                if busy {
                    ProgressView("Preparing models and checking the recording…")
                } else {
                    Button("Find Speaker Turns…") { analyze() }.disabled(store == nil)
                    Text(
                        "Downloads \(ByteCountFormatter.string(fromByteCount: MeetingSpeakerModel.manifest.totalByteCount, countStyle: .file)) of speaker models on first use."
                    ).font(.caption)
                }
                Spacer()
            }
            if let message { Text(message).textSelection(.enabled).font(.callout) }
            HStack {
                Button("Close") { close() }.keyboardShortcut(.cancelAction).disabled(busy && tab == "Notes")
                Spacer()
                if tab == "Notes" {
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
                } catch { message = error.localizedDescription }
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
            } catch { message = error.localizedDescription }
        }
    }

    private func analyze() {
        guard let store else { return }
        busy = true
        message = nil
        let entry = entry
        task = Task {
            defer { busy = false }
            do {
                turns = try await MeetingSpeakerModel.analyze(entry: entry, store: store)
                studio.refresh()
            } catch is CancellationError {} catch { message = error.localizedDescription }
        }
    }
}
