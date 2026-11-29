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
    @State private var query = ""
    @FocusState private var searching: Bool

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
                StudioRecordingView(studio: studio)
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
                    welcome
                }
            } else {
                GeometryReader { geometry in
                    HSplitView {
                        memoList.frame(minWidth: 156, idealWidth: 184, maxWidth: 230, maxHeight: .infinity)
                        recordingDetail.frame(minWidth: 252, maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .frame(width: geometry.size.width, height: geometry.size.height)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { studio.refresh() }
        .onDisappear { studio.stopPlayback() }
        .onChange(of: query) {
            if visibleSelection == nil { studio.stopPlayback() }
        }
        .background {
            if !studio.isBusy, let entry = visibleSelection, !entry.isDraft {
                renameButton(entry)
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                    .frame(width: 0, height: 0)
                    .opacity(0)
                    .accessibilityHidden(true)
            }
        }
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
            .keyboardShortcut("n", modifiers: [.command, .option])
            .help("Record a meeting or import call audio (⌥⌘N)")
    }

    private var recordButton: some View {
        Button {
            studio.start(speakers: detectSpeakers)
        } label: {
            Label("Record Memo", systemImage: "record.circle").labelStyle(.titleAndIcon)
        }
        .keyboardShortcut("n", modifiers: [.command, .shift])
        .disabled(!canRecord || !studio.libraryAvailable)
        .help(canRecord ? "Record a voice memo (⇧⌘N)" : "Finish the current session to record a memo")
    }

    private var deletion: Binding<Bool> {
        Binding(get: { deleteCandidate != nil }, set: { if !$0 { deleteCandidate = nil } })
    }

    private var matchingEntries: [MemoEntry] { studio.entries.filter { $0.matchesSearch(query) } }

    private var visibleSelection: MemoEntry? {
        studio.selection.flatMap { $0.matchesSearch(query) ? $0 : nil }
    }

    private var selection: Binding<UUID?> {
        Binding(
            get: { visibleSelection?.id },
            set: { id in
                if let entry = matchingEntries.first(where: { $0.id == id }), entry.id != studio.selection?.id {
                    studio.select(entry)
                }
            })
    }

    private var welcome: some View {
        VStack(spacing: Spacing.lg) {
            Image(systemName: "waveform")
                .font(.system(size: 29, weight: .light))
                .foregroundStyle(Color.accentColor)
                .frame(width: 64, height: 64)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18))
                .overlay {
                    RoundedRectangle(cornerRadius: 18).strokeBorder(Color.accentColor.opacity(0.16))
                }
                .accessibilityHidden(true)
            VStack(spacing: Spacing.sm) {
                Text("Let’s hear it.").font(.largeTitle.weight(.regular))
                    .accessibilityAddTraits(.isHeader)
                Text("A quick thought or a whole conversation. Studio keeps the audio and transcribes it on your Mac.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 300)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: Spacing.sm) {
                recordButton.buttonStyle(.borderedProminent)
                meetingButton.buttonStyle(.bordered)
            }
            .controlSize(.large)
            if !canRecord {
                Text("Finish the current session to record.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var memoList: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text("Recordings").font(.headline).accessibilityAddTraits(.isHeader)
                HStack(spacing: Spacing.xs) {
                    Button("Focus recording search", systemImage: "magnifyingglass") { searching = true }
                        .labelStyle(.iconOnly).buttonStyle(.borderless).keyboardShortcut("f")
                        .help("Find a recording (⌘F)")
                    TextField("Search recordings", text: $query)
                        .textFieldStyle(.plain)
                        .focused($searching)
                        .onExitCommand { query = "" }
                        .onSubmit {
                            if let entry = visibleSelection ?? matchingEntries.first, entry.id != studio.selection?.id {
                                studio.select(entry)
                            }
                        }
                    if !query.isEmpty {
                        Button("Clear Search", systemImage: "xmark.circle.fill") { query = "" }
                            .labelStyle(.iconOnly).buttonStyle(.borderless)
                    }
                }
                .padding(Spacing.xs)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                .help("Search titles and excerpts of downloaded transcripts and notes")
            }
            .padding(Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.bar)
            Divider()
            List(selection: selection) {
                ForEach(matchingEntries) { entry in
                    HStack(alignment: .top, spacing: Spacing.sm) {
                        Image(systemName: entry.memo.meetingOrigin == nil ? "waveform" : "person.2")
                            .frame(width: 19)
                            .foregroundStyle(.secondary)
                            .accessibilityLabel(entry.memo.meetingOrigin == nil ? "Memo" : "Meeting")
                        VStack(alignment: .leading, spacing: Spacing.xs) {
                            Text(entry.memo.displayTitle).font(.callout.weight(.medium)).lineLimit(2)
                            Text(entry.preview ?? (entry.isDraft ? "Recovered recording" : "Audio recording"))
                                .lineLimit(1)
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, Spacing.sm)
                    .contextMenu {
                        renameButton(entry)
                        Button("Delete Recording…", role: .destructive) { deleteCandidate = entry }
                    }
                    .tag(entry.id)
                }
            }
            .listStyle(.inset)
            .accessibilityLabel("Studio recordings")
            .onDeleteCommand { deleteCandidate = visibleSelection }
        }
    }

    @ViewBuilder private var recordingDetail: some View {
        if let entry = visibleSelection {
            reader(entry)
        } else if matchingEntries.isEmpty {
            ContentUnavailableView {
                Label("No matching recordings", systemImage: "magnifyingglass")
            } description: {
                Text("Try another title or a few words you remember.")
            } actions: {
                Button("Clear Search") { query = "" }
            }
        } else {
            ContentUnavailableView("Select a recording", systemImage: "waveform")
        }
    }

    private func reader(_ entry: MemoEntry) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            readerHeader(entry)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: Spacing.md) {
                        Text("Transcript").font(.headline).accessibilityAddTraits(.isHeader)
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
                    .padding(Spacing.xl)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Divider()
            MemoPlaybackBar(studio: studio)
                .background(.bar)
        }
        .id(entry.id)
    }

    private func readerHeader(_ entry: MemoEntry) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack {
                let meeting = entry.memo.meetingOrigin != nil
                Label(
                    entry.isDraft ? "Recovered Recording" : meeting ? "Meeting" : "Voice Memo",
                    systemImage: meeting ? "person.2" : "waveform"
                )
                .font(.callout).foregroundStyle(Color.accentColor)
                Spacer()
                if let text = studio.transcript, !text.isEmpty {
                    Button("Copy Transcript", systemImage: "doc.on.doc") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(text, forType: .string)
                    }
                    .labelStyle(.iconOnly).buttonStyle(.borderless).help("Copy transcript")
                    ShareLink(item: text, subject: Text(entry.memo.displayTitle)) {
                        Label("Share Transcript", systemImage: "square.and.arrow.up")
                    }
                    .labelStyle(.iconOnly).buttonStyle(.borderless).help("Share a copy of the transcript")
                }
                recordingActions(entry)
            }
            Text(entry.memo.displayTitle).font(.title.weight(.regular)).lineLimit(2)
                .accessibilityAddTraits(.isHeader)
                .textSelection(.enabled)
            if !entry.isDraft {
                HStack {
                    Button("Notes & Speakers…", systemImage: "note.text") { meetingDetails = entry }
                        .buttonStyle(.bordered).controlSize(.small)
                    Spacer(minLength: 0)
                    if entry.memo.customTitle != nil {
                        Text(entry.memo.createdAt.formatted(date: .abbreviated, time: .omitted))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(.horizontal, Spacing.xl)
        .padding(.vertical, Spacing.lg)
        .background(.thinMaterial)
    }

    private func recordingActions(_ entry: MemoEntry) -> some View {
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
            Label("Recording Actions", systemImage: "ellipsis.circle").labelStyle(.iconOnly)
        }
        .menuStyle(.borderlessButton).fixedSize().menuIndicator(.hidden).help("Recording actions")
    }
}
