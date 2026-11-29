// A native voice memo library with one recording control and a readable, selectable transcript.

import AppKit
import ReechoCore
import SwiftUI

struct StudioPage: View {
    let studio: StudioModel
    let canRecord: Bool
    @State private var deleteCandidate: MemoEntry?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Voice Memos").font(.title2.bold())
                    statusLine.font(.callout).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if studio.isRecording {
                    Button("Stop & Save", systemImage: "stop.fill") { studio.stop() }
                        .buttonStyle(.borderedProminent)
                } else if studio.phase == .transcribing {
                    Button("Transcribe Later") { studio.cancelTranscription() }
                        .help("Keep the recording and stop transcribing.")
                } else {
                    Button("Record Memo", systemImage: "mic.fill") { studio.start() }
                        .buttonStyle(.borderedProminent)
                        .disabled(studio.isBusy || !canRecord)
                        .help("Save a microphone recording and transcribe it on this Mac.")
                }
            }
            .padding()
            if let notice = studio.notice {
                HStack(alignment: .top) {
                    Image(systemName: "exclamationmark.circle")
                    Text(notice).font(.callout).textSelection(.enabled)
                    Spacer()
                    Button("Dismiss", systemImage: "xmark") { studio.notice = nil }.labelStyle(.iconOnly)
                }
                .padding(.horizontal).padding(.bottom, 8)
            }
            Divider()
            if studio.entries.isEmpty {
                if studio.loadingLibrary {
                    ProgressView("Opening library…").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if studio.isRecording {
                    ContentUnavailableView(
                        "Recording your memo", systemImage: "mic.fill",
                        description: Text("Choose Stop & Save when you’re finished."))
                } else if studio.isBusy {
                    ProgressView().controlSize(.regular).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ContentUnavailableView(
                        "No Voice Memos", systemImage: "waveform",
                        description: Text("Record a thought. Its audio and transcript will appear together here."))
                }
            } else {
                VSplitView {
                    List(selection: selection) {
                        ForEach(studio.entries) { entry in
                            HStack {
                                Image(systemName: entry.isDraft ? "arrow.up.doc" : "waveform")
                                    .foregroundStyle(.secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.preview ?? (entry.isDraft ? "Recovered recording" : "Voice memo"))
                                        .lineLimit(1)
                                    Text(entry.memo.createdAt.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 2)
                            .tag(entry.id)
                        }
                    }
                    .listStyle(.inset)
                    .disabled(studio.isBusy)
                    .frame(minHeight: 75, idealHeight: 165)
                    detail.frame(minHeight: 140)
                }
            }
        }
        .onAppear { studio.refresh() }
        .onDisappear { studio.stopPlayback() }
        .toolbar {
            ToolbarItem {
                Button("Refresh Library", systemImage: "arrow.clockwise") { studio.refresh() }
                    .disabled(studio.isBusy)
                    .help("Check the library for new or downloaded memos")
            }
        }
        .confirmationDialog("Delete this voice memo?", isPresented: deletion, presenting: deleteCandidate) { entry in
            Button("Delete Memo", role: .destructive) { studio.delete(entry) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("This removes its recording and transcript from this library.")
        }
    }

    private var deletion: Binding<Bool> {
        Binding(get: { deleteCandidate != nil }, set: { if !$0 { deleteCandidate = nil } })
    }

    private var selection: Binding<UUID?> {
        Binding(
            get: { studio.selection?.id },
            set: { id in
                if let entry = studio.entries.first(where: { $0.id == id }) { studio.select(entry) }
            })
    }

    @ViewBuilder private var statusLine: some View {
        switch studio.phase {
        case .idle:
            if !canRecord {
                Text("Finish the current session to record a memo.")
            } else if !studio.entries.isEmpty {
                Text(studio.entries.count == 1 ? "1 recording" : "\(studio.entries.count) recordings")
            }
        case .preparing: Text("Preparing microphone…")
        case .recording(let start):
            HStack(spacing: 4) {
                Circle().fill(.red).frame(width: 7, height: 7)
                Text("Recording")
                Text(start, style: .timer).monospacedDigit().fixedSize()
            }
        case .saving: Text("Saving recording…")
        case .transcribing: Text("Transcribing on this Mac…")
        case .cancelling: Text("Stopping transcription…")
        case .deleting: Text("Deleting memo…")
        }
    }

    @ViewBuilder private var detail: some View {
        if let entry = studio.selection {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Transcript").font(.headline)
                    Spacer()
                    Button(
                        studio.playing ? "Stop Playback" : "Play Recording",
                        systemImage: studio.playing ? "stop.fill" : "play.fill"
                    ) { studio.togglePlayback() }
                    .disabled(studio.isBusy || studio.loadingAudio)
                    if let text = studio.transcript, !text.isEmpty {
                        Button("Copy Transcript", systemImage: "doc.on.doc") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(text, forType: .string)
                        }.labelStyle(.iconOnly).help("Copy transcript")
                    }
                    Button("Delete Memo", systemImage: "trash") { deleteCandidate = entry }
                        .labelStyle(.iconOnly).disabled(studio.isBusy)
                        .help("Delete the audio and transcript")
                }
                if let text = studio.transcript {
                    if text.isEmpty {
                        Text("No speech detected in this recording.").foregroundStyle(.secondary)
                    } else {
                        ScrollView {
                            Text(text).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(minHeight: 40)
                    }
                } else if studio.readingText {
                    ProgressView().controlSize(.small)
                } else {
                    Text(
                        entry.isDraft
                            ? "This recording is still on this Mac." : "The audio is saved. A transcript is pending."
                    )
                    .foregroundStyle(.secondary)
                    Button(entry.isDraft ? "Save & Transcribe" : "Transcribe Recording") { studio.retry() }
                        .disabled(studio.isBusy || !canRecord)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
