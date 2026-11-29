// The Studio library and its selected recording share a window. Playback stays with the selection.

import AppKit
import ReechoCore
import SwiftUI

struct StudioPage: View {
    let studio: StudioModel
    let canRecord: Bool
    @State private var setupMeeting = false
    @State private var assistantAccess = false
    @AppStorage("studio.detectSpeakersInMemos") private var detectSpeakers = false
    @State private var confirmDetection = false
    var openStorage: () -> Void = {}
    @State private var meetingDetails: MemoEntry?
    @State private var renameCandidate: MemoEntry?
    @State private var name = ""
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
                        Label("No recordings", systemImage: "mic")
                    } description: {
                        if !canRecord { Text("Finish the current session to record a memo.") }
                    } actions: {
                        HStack {
                            recordButton
                            meetingButton
                        }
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
                if !studio.entries.isEmpty && !studio.isBusy {
                    recordButton
                    meetingButton
                }
                Menu {
                    Button("Assistant Access…") { assistantAccess = true }.disabled(!studio.libraryAvailable)
                    Toggle(
                        "Detect Speakers in New Memos",
                        isOn: Binding(
                            get: { detectSpeakers },
                            set: { enabled in
                                if enabled { confirmDetection = true } else { detectSpeakers = false }
                            }))
                    Divider()
                    Button("Refresh Library") { studio.refresh() }
                    Button("Storage Settings…", action: openStorage)
                } label: {
                    Label("Library Options", systemImage: "ellipsis.circle")
                }
                .help("Library options").disabled(studio.isBusy)
            }
        }
        .sheet(isPresented: $setupMeeting) {
            if let folder = studio.libraryFolder {
                MeetingSetupSheet(studio: studio, canRecord: canRecord, folder: folder)
            }
        }
        .sheet(isPresented: $assistantAccess) {
            if let folder = studio.libraryFolder { AssistantAccessSheet(folder: folder) }
        }
        .alert("Detect speakers in new memos?", isPresented: $confirmDetection) {
            Button("Enable Detection") { detectSpeakers = true }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "Reecho downloads speaker models on first use. When it finds two distinct voices, the memo becomes a meeting in Studio. Its transcript stays private to your library until you allow assistant access."
            )
        }
        .sheet(item: $meetingDetails) { entry in
            MeetingDetailsSheet(entry: entry, studio: studio)
        }
        .sheet(item: $renameCandidate) { entry in
            VStack(alignment: .leading, spacing: 12) {
                Text("Rename recording").font(.headline)
                TextField(entry.memo.createdAt.formatted(date: .abbreviated, time: .shortened), text: $name)
                    .accessibilityLabel("Recording title")
                HStack {
                    Spacer()
                    Button("Cancel") { renameCandidate = nil }.keyboardShortcut(.cancelAction)
                    Button("Save") {
                        studio.rename(entry.memo, to: name)
                        renameCandidate = nil
                    }.keyboardShortcut(.defaultAction).disabled(name.count > 200)
                }
            }.padding(20).frame(width: 340)
        }
        .confirmationDialog("Delete this recording?", isPresented: deletion, presenting: deleteCandidate) { entry in
            Button("Delete Recording", role: .destructive) { studio.delete(entry) }
            Button("Cancel", role: .cancel) {}
        } message: { entry in
            Text(
                entry.isDraft
                    ? "The recovered recording will be deleted from this Mac."
                    : "The recording, transcript and any meeting notes will be deleted from this library and Macs that sync it."
            )
        }
    }

    private func renameButton(_ entry: MemoEntry) -> some View {
        Button("Rename…") {
            name = entry.memo.customTitle ?? ""
            renameCandidate = entry
        }.disabled(entry.isDraft)
    }

    private var meetingButton: some View {
        Button("Record Meeting…", systemImage: "person.2") { setupMeeting = true }
            .labelStyle(.titleAndIcon).disabled(!canRecord || !studio.libraryAvailable)
            .help("Record a meeting or import call audio (beta)")
    }

    private var recordButton: some View {
        Button {
            studio.start(speakers: detectSpeakers)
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
                    HStack(spacing: 4) {
                        if entry.memo.meetingOrigin != nil {
                            Image(systemName: "person.2").accessibilityLabel("Meeting")
                        }
                        Text(entry.memo.displayTitle)
                    }
                    .font(.body.weight(.semibold)).lineLimit(2, reservesSpace: true)
                    Text(entry.preview ?? (entry.isDraft ? "Recovered recording" : "Audio recording"))
                        .lineLimit(1)
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 5)
                .contextMenu {
                    renameButton(entry)
                    Button("Delete Recording…", role: .destructive) { deleteCandidate = entry }
                }
                .tag(entry.id)
            }
        }
        .listStyle(.inset)
        .environment(\.defaultMinListRowHeight, 62)
        .accessibilityLabel("Studio recordings")
    }

    private var recordingSession: some View {
        VStack(spacing: 0) {
            if let title = studio.liveTitle {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title).font(.title2.weight(.semibold)).lineLimit(2)
                            .accessibilityAddTraits(.isHeader)
                        if case .recording(let start) = studio.phase {
                            Label {
                                HStack(spacing: 6) {
                                    Text("Recording")
                                    Text(start, style: .timer).monospacedDigit()
                                }
                            } icon: {
                                Image(systemName: "record.circle.fill").foregroundStyle(.red)
                            }
                        }
                    }
                    Spacer()
                    sessionActions
                }
                .padding(20)
                Divider()
                liveTranscript
            } else {
                sessionActions.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var sessionActions: some View {
        VStack(spacing: 16) {
            switch studio.phase {
            case .recording:
                Button("Stop & Save", systemImage: "stop.fill") { studio.stop() }
                    .buttonStyle(.borderedProminent).controlSize(.large)
            case .detecting:
                ProgressView("Finding speakers…")
                Button("Stop Speaker Detection") { studio.cancelTranscription() }
            case .transcribing:
                ProgressView()
                Text("Finalizing transcript…").font(.headline)
                Button("Transcribe Later") { studio.cancelTranscription() }
            case .importing: ProgressView("Importing meeting audio…")
            case .choosingApp: ProgressView("Choose the app playing your call…")
            case .preparing: ProgressView("Opening microphone…")
            case .saving: ProgressView("Saving recording…")
            case .cancelling: ProgressView("Stopping transcription…")
            case .deleting: ProgressView("Deleting memo…")
            case .idle: EmptyView()
            }
        }
    }

    private var liveTranscript: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Live Transcript · Provisional", systemImage: "text.bubble")
                .font(.headline).accessibilityAddTraits(.isHeader)
            if studio.liveUnavailable {
                Text("Live transcription is unavailable. Studio will try again after you save.")
                    .font(.callout).foregroundStyle(.secondary)
            } else if studio.liveText.isEmpty {
                Text(studio.isRecording ? "Waiting for speech…" : "The final transcript will appear after processing.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(studio.liveText).lineSpacing(4).foregroundStyle(.secondary).textSelection(.enabled)
                        Color.clear.frame(height: 1).accessibilityHidden(true).id("live-transcript-end")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: studio.liveText) {
                    scroll.scrollTo("live-transcript-end", anchor: .bottom)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func reader(_ entry: MemoEntry) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollViewReader { proxy in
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
                                if !entry.isDraft {
                                    Button(entry.memo.meetingOrigin == nil ? "Mark as Meeting" : "Mark as Voice Memo") {
                                        studio.editRecording(entry.id) {
                                            try $0.classifyAsMeeting(entry.memo.meetingOrigin == nil, for: entry.id)
                                        }
                                    }
                                    if entry.memo.meetingOrigin != nil {
                                        Toggle(
                                            "Include in Assistant Access",
                                            isOn: Binding(
                                                get: { entry.memo.sharedWithAuthorizedAssistants },
                                                set: { value in
                                                    studio.editRecording(entry.id) {
                                                        try $0.setAssistantSharing(value, for: entry.id)
                                                    }
                                                }))
                                    }
                                }
                                renameButton(entry)
                                Button("Delete Recording…", role: .destructive) { deleteCandidate = entry }
                            } label: {
                                Label("Memo Actions", systemImage: "ellipsis.circle").labelStyle(.iconOnly)
                            }
                            .menuStyle(.borderlessButton).fixedSize().menuIndicator(.hidden).help("Memo actions")
                        }
                        if !entry.isDraft {
                            Button("Notes & Speakers…") { meetingDetails = entry }
                        }
                        if let text = studio.transcript {
                            if text.isEmpty {
                                Text("No speech detected.").foregroundStyle(.secondary)
                            } else {
                                if let passages = studio.passages, !passages.isEmpty {
                                    PassageReader(studio: studio, passages: passages, original: text, scroll: proxy)
                                } else {
                                    Text(text).font(.body).lineSpacing(4).textSelection(.enabled)
                                    Button("Generate Playback Timings") { studio.retry() }
                                        .disabled(!canRecord).help(
                                            "Transcribe this recording again to follow along during playback. The original transcript is kept."
                                        )
                                }
                            }
                        } else if studio.readingText {
                            ProgressView().controlSize(.small).accessibilityLabel("Loading transcript")
                        } else {
                            Text(
                                entry.isDraft
                                    ? "This recording was interrupted. Its audio is on this Mac." : "Audio saved."
                            )
                            .foregroundStyle(.secondary)
                            Button(entry.isDraft ? "Save & Transcribe" : "Transcribe Recording") { studio.retry() }
                                .disabled(!canRecord)
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Divider()
            MemoPlaybackBar(studio: studio)
        }
    }
}
