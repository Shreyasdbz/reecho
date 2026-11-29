// The Studio library and its selected recording share a window. Playback stays with the selection.

import AppKit
import ReechoCore
import SwiftUI

struct StudioPage: View {
    let studio: StudioModel
    let canRecord: Bool
    var openStorage: () -> Void = {}
    @State private var deleteCandidate: MemoEntry?

    var body: some View {
        VStack(spacing: 0) {
            if let notice = studio.notice, studio.libraryAvailable {
                HStack(alignment: .firstTextBaseline) {
                    Image(systemName: "info.circle").accessibilityHidden(true)
                    Text(notice).textSelection(.enabled)
                    Spacer()
                    Button("Dismiss", systemImage: "xmark") { studio.notice = nil }
                        .labelStyle(.iconOnly).buttonStyle(.borderless).help("Dismiss message")
                }
                .font(.callout).padding(12)
                Divider()
            }
            if studio.isBusy {
                recordingSession
            } else if studio.entries.isEmpty {
                if studio.loadingLibrary {
                    ProgressView("Opening library…")
                } else if !studio.libraryAvailable, let notice = studio.notice {
                    ContentUnavailableView {
                        Label("Library unavailable", systemImage: "folder.badge.questionmark")
                    } description: {
                        Text(notice)
                    } actions: {
                        Button("Storage Settings…", action: openStorage)
                    }
                } else {
                    ContentUnavailableView {
                        Label("No voice memos", systemImage: "mic")
                    } description: {
                        if !canRecord { Text("Finish the current session to record a memo.") }
                    } actions: {
                        recordButton
                    }
                }
            } else {
                HSplitView {
                    memoList.frame(minWidth: 140, idealWidth: 180, maxWidth: 205)
                    if let entry = studio.selection {
                        reader(entry).frame(minWidth: 195)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { studio.refresh() }
        .onDisappear { studio.stopPlayback() }
        .toolbar {
            ToolbarItemGroup {
                if !studio.entries.isEmpty && !studio.isBusy { recordButton }
                Menu {
                    Button("Refresh Library") { studio.refresh() }
                    Button("Storage Settings…", action: openStorage)
                } label: {
                    Label("Library Options", systemImage: "ellipsis.circle")
                }
                .help("Library options").disabled(studio.isBusy)
            }
        }
        .confirmationDialog("Delete this memo?", isPresented: deletion, presenting: deleteCandidate) { entry in
            Button("Delete Memo", role: .destructive) { studio.delete(entry) }
            Button("Cancel", role: .cancel) {}
        } message: { entry in
            Text(
                entry.isDraft
                    ? "The recovered recording will be deleted from this Mac."
                    : "The audio and transcript will be deleted from this library and from Macs that sync it.")
        }
    }

    private var recordButton: some View {
        Button {
            studio.start()
        } label: {
            Label("Record Memo", systemImage: "record.circle").labelStyle(.titleAndIcon)
        }
        .keyboardShortcut("n", modifiers: [.command, .shift])
        .disabled(!canRecord)
        .help(canRecord ? "Record a voice memo" : "Finish the current session to record a memo")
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

    private var memoList: some View {
        List(selection: selection) {
            ForEach(studio.entries) { entry in
                VStack(alignment: .leading, spacing: 5) {
                    Text(entry.preview ?? (entry.isDraft ? "Recovered recording" : "Voice memo"))
                        .font(.body.weight(.semibold)).lineLimit(2, reservesSpace: true)
                    Text(entry.memo.createdAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 5)
                .contextMenu {
                    Button("Delete Memo…", role: .destructive) { deleteCandidate = entry }
                }
                .tag(entry.id)
            }
        }
        .listStyle(.inset)
        .environment(\.defaultMinListRowHeight, 62)
        .accessibilityLabel("Voice memos")
    }

    @ViewBuilder private var recordingSession: some View {
        VStack(spacing: 16) {
            switch studio.phase {
            case .recording(let start):
                Label("Recording", systemImage: "record.circle.fill")
                    .font(.headline).foregroundStyle(.red)
                Text(start, style: .timer).monospacedDigit().font(.largeTitle.weight(.light))
                    .fixedSize()
                Button("Stop & Save", systemImage: "stop.fill") { studio.stop() }
                    .buttonStyle(.borderedProminent).controlSize(.large)
            case .transcribing:
                ProgressView()
                Text("Transcribing memo…").font(.headline)
                Button("Transcribe Later") { studio.cancelTranscription() }
            case .preparing: ProgressView("Opening microphone…")
            case .saving: ProgressView("Saving recording…")
            case .cancelling: ProgressView("Stopping transcription…")
            case .deleting: ProgressView("Deleting memo…")
            case .idle: EmptyView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func reader(_ entry: MemoEntry) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .center) {
                        Text("Transcript").font(.title2.weight(.semibold))
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        if let text = studio.transcript, !text.isEmpty {
                            Button("Copy Transcript", systemImage: "doc.on.doc") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(text, forType: .string)
                            }
                            .labelStyle(.iconOnly).buttonStyle(.borderless).help("Copy transcript")
                        }
                        Menu {
                            Button("Delete Memo…", role: .destructive) { deleteCandidate = entry }
                        } label: {
                            Label("Memo Actions", systemImage: "ellipsis.circle").labelStyle(.iconOnly)
                        }
                        .menuStyle(.borderlessButton).fixedSize().menuIndicator(.hidden).help("Memo actions")
                    }
                    if let text = studio.transcript {
                        if text.isEmpty {
                            Text("No speech detected.").foregroundStyle(.secondary)
                        } else {
                            Text(text).font(.body).lineSpacing(4).textSelection(.enabled)
                        }
                    } else if studio.readingText {
                        ProgressView().controlSize(.small).accessibilityLabel("Loading transcript")
                    } else {
                        Text(
                            entry.isDraft ? "This recording was interrupted. Its audio is on this Mac." : "Audio saved."
                        )
                        .foregroundStyle(.secondary)
                        Button(entry.isDraft ? "Save & Transcribe" : "Transcribe Recording") { studio.retry() }
                            .disabled(!canRecord)
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            MemoPlaybackBar(studio: studio)
        }
    }
}

private struct MemoPlaybackBar: View {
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
