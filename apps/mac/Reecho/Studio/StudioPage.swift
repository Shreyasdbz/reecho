// The Studio library and its selected recording share a window. Playback stays with the selection.

import AppKit
import ReechoCore
import SwiftUI

struct StudioPage: View {
    @Bindable var studio: StudioModel
    let canRecord: Bool
    let showsLive: Bool
    let automaticSummaries: Bool
    let speechSettings: ReechoSettings
    let start: (StudioCaptureAction) -> Void
    let importAudio: () -> Void
    @State private var assistantAccess = false
    @Binding var detectSpeakers: Bool
    @State private var confirmDetection = false
    var openStorage: () -> Void = {}
    var openModels: () -> Void = {}
    @State private var meetingDetails: MemoEntry?
    @State private var renameCandidate: MemoEntry?
    @State private var name = ""
    @State private var deleteCandidate: MemoEntry?
    @AppStorage("studio.recordings.sort") private var sort = RecordingSort.newest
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
            if showsLive, studio.liveTitle != nil {
                StudioRecordingView(studio: studio)
            } else {
                library.frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onDisappear {
            studio.recordingQuery = ""
            studio.stopPlayback()
            studio.readAloud.stop()
        }
        .onChange(of: visibleSelection?.id) { _, id in
            if id == nil {
                studio.stopPlayback()
                studio.readAloud.stop()
            }
        }
        .onChange(of: showsLive) { _, live in if live { studio.readAloud.stop() } }
        .onChange(of: studio.lastPublishedRecordingID) {
            studio.recordingQuery = ""
        }
        .background {
            if !showsLive, !studio.isBusy, let entry = visibleSelection, !entry.isDraft {
                renameButton(entry)
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                    .frame(width: 0, height: 0)
                    .opacity(0)
                    .accessibilityHidden(true)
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
                entry.memo.isScreenRecording
                    ? "The video and transcript will be deleted from this Mac."
                    : entry.isDraft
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

    private var deletion: Binding<Bool> {
        Binding(get: { deleteCandidate != nil }, set: { if !$0 { deleteCandidate = nil } })
    }

    private var matchingEntries: [MemoEntry] {
        let sections = recordingSections
        return sections.pinned + sections.unpinned
    }

    private var recordingSections: RecordingSections {
        RecordingSections(studio.entries, filter: studio.recordingFilter, sort: sort, query: studio.recordingQuery)
    }

    private var visibleSelection: MemoEntry? {
        guard let id = studio.selection?.id else { return nil }
        return matchingEntries.first { $0.id == id }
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

    private var launchpad: some View {
        VStack(spacing: Spacing.md) {
            Text("A quick thought or a whole conversation?")
                .font(.title2.weight(.regular))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: Spacing.md) {
                ForEach(StudioCaptureAction.allCases) { action in
                    Button {
                        start(action)
                    } label: {
                        VStack(alignment: .leading, spacing: Spacing.sm) {
                            HStack(alignment: .top) {
                                Image(systemName: action.symbol)
                                    .font(.system(size: 22, weight: .light))
                                    .foregroundStyle(Color.accentColor)
                                    .accessibilityHidden(true)
                                Spacer(minLength: Spacing.xs)
                                Text(action == .screen ? "Beta" : action.shortcutLabel)
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                                    .accessibilityHidden(true)
                            }
                            VStack(alignment: .leading, spacing: Spacing.xxs) {
                                Text(action.title).font(.headline.weight(.medium))
                                Text(captureDescription(action))
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .buttonStyle(CaptureCardStyle(primary: action == .memo))
                    .help(
                        action == .screen
                            ? "Record a display or window (Beta)" : "\(action.commandTitle) (\(action.shortcutLabel))"
                    )
                    .accessibilityLabel(action.commandTitle)
                }
            }
            .disabled(!canRecord || !studio.libraryAvailable)
            Button("Import Audio…", systemImage: "square.and.arrow.down", action: importAudio)
                .disabled(!canRecord || !studio.libraryAvailable)
            if !canRecord && studio.libraryAvailable {
                Text("Finish the current audio session to start a recording.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: 520)
        .padding(.horizontal, Spacing.xl)
        .padding(.vertical, Spacing.md)
        .frame(maxWidth: .infinity)
    }

    private func captureDescription(_ action: StudioCaptureAction) -> String {
        switch action {
        case .memo: "Capture a quick thought"
        case .meeting: "Set up a conversation"
        case .screen: "Record a display or window"
        }
    }

    @ViewBuilder private var library: some View {
        if studio.entries.isEmpty {
            VStack(spacing: 0) {
                if studio.loadingLibrary {
                    ProgressView("Opening library…").frame(maxHeight: .infinity)
                } else if !studio.libraryAvailable, let notice = studio.notice {
                    LibraryEmptyState(
                        title: "Library unavailable", symbol: "folder.badge.questionmark", message: notice
                    ) {
                        Button("Storage Settings…", action: openStorage)
                    }
                } else if !studio.isBusy && studio.libraryAvailable {
                    launchpad.frame(maxHeight: .infinity)
                } else {
                    LibraryEmptyState(
                        title: "Your recordings go here", symbol: "waveform",
                        message: "Studio keeps the audio and transcribes it on your Mac."
                    )
                    .frame(maxHeight: .infinity)
                }
                libraryFooter
            }
        } else {
            GeometryReader { geometry in
                if geometry.size.width < 480 {
                    HStack(spacing: 0) {
                        memoList.frame(width: 216)
                        Divider()
                        recordingDetail.frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    HSplitView {
                        memoList.frame(minWidth: 216, idealWidth: 224, maxWidth: 250, maxHeight: .infinity)
                        recordingDetail.frame(minWidth: 228, maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .frame(width: geometry.size.width, height: geometry.size.height)
                }
            }
        }
    }

    private var libraryFooter: some View {
        Menu("Library Options", systemImage: "gearshape") {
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
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .disabled(studio.isBusy)
    }

    private var memoList: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack {
                    Text("Recordings").font(.headline).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Menu {
                        Picker("Sort by", selection: $sort) {
                            ForEach(RecordingSort.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        Picker("Filter", selection: $studio.recordingFilter) {
                            ForEach(RecordingFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                    } label: {
                        Image(
                            systemName: studio.recordingFilter == .all
                                ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .accessibilityLabel("Sort and filter recordings")
                    .help("Sort: \(sort.rawValue) · Filter: \(studio.recordingFilter.rawValue)")
                }
                HStack(spacing: Spacing.xs) {
                    Button("Focus recording search", systemImage: "magnifyingglass") { searching = true }
                        .labelStyle(.iconOnly).buttonStyle(.borderless).keyboardShortcut("f")
                        .help("Find a recording (⌘F)")
                    TextField("Search recordings", text: $studio.recordingQuery)
                        .textFieldStyle(.plain)
                        .focused($searching)
                        .onExitCommand { studio.recordingQuery = "" }
                        .onSubmit {
                            if let entry = visibleSelection ?? matchingEntries.first, entry.id != studio.selection?.id {
                                studio.select(entry)
                            }
                        }
                    if !studio.recordingQuery.isEmpty {
                        Button("Clear Search", systemImage: "xmark.circle.fill") { studio.recordingQuery = "" }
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
                let sections = recordingSections
                if !sections.pinned.isEmpty {
                    Section("Pinned") {
                        ForEach(sections.pinned, content: recordingRow)
                    }
                }
                if sections.pinned.isEmpty {
                    ForEach(sections.unpinned, content: recordingRow)
                } else if !sections.unpinned.isEmpty {
                    Section("Recordings") {
                        ForEach(sections.unpinned, content: recordingRow)
                    }
                }
            }
            .listStyle(.inset)
            .accessibilityLabel("Studio recordings")
            .onDeleteCommand { if !studio.isBusy { deleteCandidate = visibleSelection } }
            .onCommand(#selector(NSText.copy(_:))) {
                guard let entry = visibleSelection, !entry.isDraft else { return }
                Task { await studio.copyTranscript(entry) }
            }
            Divider()
            libraryFooter
        }
    }

    private func recordingRow(_ entry: MemoEntry) -> some View {
        Group {
            if entry.isDraft {
                recordingLabel(entry)
            } else {
                recordingLabel(entry).modifier(
                    RowCopyAction(
                        title: "Copy Transcript", target: entry.memo.displayTitle,
                        isSelected: entry.id == visibleSelection?.id
                    ) { await studio.copyTranscript(entry) })
            }
        }
        .swipeActions(edge: .leading) {
            if !entry.isDraft, !studio.isBusy {
                pinButton(entry).tint(Color.accentColor)
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !studio.isBusy {
                Button("Delete", systemImage: "trash", role: .destructive) { deleteCandidate = entry }
            }
        }
        .contextMenu {
            if !entry.isDraft {
                Button("Copy Transcript", systemImage: "doc.on.doc") {
                    Task { await studio.copyTranscript(entry) }
                }
            }
            if !studio.isBusy { recordingActionItems(entry) }
        }
        .tag(entry.id)
    }

    private func recordingLabel(_ entry: MemoEntry) -> some View {
        let meeting = entry.memo.meetingOrigin != nil
        return Label {
            VStack(alignment: .leading) {
                HStack {
                    Text(entry.memo.displayTitle).lineLimit(2)
                    if entry.memo.isPinned && !entry.isDraft {
                        Image(systemName: "pin.fill").foregroundStyle(.secondary).accessibilityLabel("Pinned")
                    }
                }
                .font(.callout.weight(.medium))
                Text(entry.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        } icon: {
            Image(systemName: entry.memo.isScreenRecording ? "video" : meeting ? "person.2" : "waveform")
                .foregroundStyle(.secondary)
                .accessibilityLabel(entry.memo.isScreenRecording ? "Screen Recording" : meeting ? "Meeting" : "Memo")
        }
    }

    @ViewBuilder private var recordingDetail: some View {
        if let entry = visibleSelection {
            reader(entry)
        } else if matchingEntries.isEmpty {
            LibraryEmptyState(
                title: "No matching recordings", symbol: "magnifyingglass",
                message: "Try another search or change the recording filter."
            ) {
                if !studio.recordingQuery.isEmpty { Button("Clear Search") { studio.recordingQuery = "" } }
                if studio.recordingFilter != .all { Button("Show All Recordings") { studio.recordingFilter = .all } }
            }
        } else {
            LibraryEmptyState(title: "Select a recording", symbol: "waveform")
        }
    }

    private func reader(_ entry: MemoEntry) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            readerHeader(entry)
            Divider()
            StudioSpeechTransport(reader: studio.readAloud)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: Spacing.md) {
                        if entry.memo.isScreenRecording {
                            StudioVideoPlayer(entry: entry, studio: studio)
                        }
                        if studio.summaries.summary != nil {
                            summarySection(entry)
                        }
                        Text("Transcript").font(.headline).accessibilityAddTraits(.isHeader)
                        if let text = studio.transcript {
                            if text.allSatisfy(\.isWhitespace) {
                                Text("No speech detected.").foregroundStyle(.secondary)
                            } else {
                                StudioReadAloudControls(studio: studio, content: .transcript, settings: speechSettings)
                                if let passages = studio.passages, !passages.isEmpty {
                                    PassageReader(
                                        studio: studio, entry: entry, passages: passages, original: text, scroll: proxy)
                                } else {
                                    Text(text).font(.body).lineSpacing(4).textSelection(.enabled)
                                    Button("Generate Playback Timings") { studio.retry(generatingTimings: true) }
                                        .disabled(!canRecord || studio.isBusy || studio.readingText).help(
                                            "Generate timed captions without replacing the original transcript."
                                        )
                                    Text("Generate playback timings to follow along and export captions.")
                                        .font(.callout).foregroundStyle(.secondary)
                                }
                            }
                        } else if studio.readingText {
                            ProgressView().controlSize(.small).accessibilityLabel("Loading transcript")
                        } else {
                            Text(
                                entry.isDraft
                                    ? "This recording was interrupted. Its original file is on this Mac."
                                    : entry.memo.isScreenRecording ? "Video saved." : "Audio saved."
                            )
                            .foregroundStyle(.secondary)
                            Button(entry.isDraft ? "Save & Transcribe" : "Transcribe Recording") { studio.retry() }
                                .disabled(!canRecord || studio.isBusy)
                        }
                        if studio.summaries.summary == nil {
                            summarySection(entry)
                        }
                    }
                    .padding(Spacing.xl)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if !entry.memo.isScreenRecording {
                Divider()
                MemoPlaybackBar(studio: studio)
                    .background(.bar)
                    .disabled(studio.isBusy)
            }
        }
        .id(entry.id)
    }

    @ViewBuilder private func summarySection(_ entry: MemoEntry) -> some View {
        if let text = studio.transcript, !text.isEmpty, !entry.isDraft {
            StudioSummarySection(
                studio: studio, automatic: automaticSummaries, speechSettings: speechSettings, openModels: openModels)
        }
    }

    private func readerHeader(_ entry: MemoEntry) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack {
                let meeting = entry.memo.meetingOrigin != nil
                Label(
                    entry.isDraft
                        ? "Recovered Recording"
                        : entry.memo.isScreenRecording ? "Screen Recording" : meeting ? "Meeting" : "Voice Memo",
                    systemImage: entry.memo.isScreenRecording ? "video" : meeting ? "person.2" : "waveform"
                )
                .font(.callout).foregroundStyle(Color.accentColor)
                Spacer()
                if let text = studio.transcript, !text.isEmpty {
                    Button("Copy Transcript", systemImage: "doc.on.doc") {
                        Task { await studio.copyTranscript(entry) }
                    }
                    .labelStyle(.iconOnly).buttonStyle(.borderless).help("Copy transcript")
                    ShareLink(item: text, subject: Text(entry.memo.displayTitle)) {
                        Label("Share Transcript", systemImage: "square.and.arrow.up")
                    }
                    .labelStyle(.iconOnly).buttonStyle(.borderless).help("Share a copy of the transcript")
                }
                recordingActions(entry).disabled(studio.isBusy)
            }
            Text(entry.memo.displayTitle).font(.title.weight(.regular)).lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .textSelection(.enabled)
            if !entry.isDraft {
                HStack {
                    Button("Notes & Speakers…", systemImage: "note.text") { meetingDetails = entry }
                        .buttonStyle(.bordered).controlSize(.small)
                        .disabled(studio.isBusy)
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
            recordingActionItems(entry)
        } label: {
            Label("Recording Actions", systemImage: "ellipsis.circle").labelStyle(.iconOnly)
        }
        .menuStyle(.borderlessButton).fixedSize().menuIndicator(.hidden).help("Recording actions")
    }

    private func pinButton(_ entry: MemoEntry) -> some View {
        Button(entry.memo.isPinned ? "Unpin" : "Pin", systemImage: entry.memo.isPinned ? "pin.slash" : "pin") {
            studio.togglePin(entry)
        }
    }

    @ViewBuilder private func recordingActionItems(_ entry: MemoEntry) -> some View {
        let captionsHelp = studio.captionExportHelp(for: entry)
        let videoHelp = studio.videoExportHelp(for: entry)
        if !entry.isDraft {
            pinButton(entry)
        }
        renameButton(entry)
        if !entry.isDraft {
            Button("Share Transcript", systemImage: "square.and.arrow.up") { studio.shareTranscript(entry) }
            Menu("Export Captions", systemImage: "captions.bubble") {
                Button("SubRip (.srt)…") { studio.exportCaptions(entry, as: .srt) }
                    .disabled(captionsHelp != nil)
                Button("WebVTT (.vtt)…") { studio.exportCaptions(entry, as: .vtt) }
                    .disabled(captionsHelp != nil)
                if let captionsHelp {
                    Text(captionsHelp)
                }
            }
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
        Button("Export Video with Captions…", systemImage: "film") {
            studio.exportCaptionedVideo(entry)
        }
        .disabled(videoHelp != nil)
        if let captionsHelp, captionsHelp != videoHelp {
            Text(captionsHelp)
        }
        if let videoHelp {
            Text(videoHelp)
        }
        Button("Delete Recording…", role: .destructive) { deleteCandidate = entry }
    }
}

private struct CaptureCardStyle: ButtonStyle {
    let primary: Bool

    func makeBody(configuration: Configuration) -> some View {
        Card(label: configuration.label, primary: primary, pressed: configuration.isPressed)
    }

    private struct Card: View {
        let label: Configuration.Label
        let primary: Bool
        let pressed: Bool
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.isEnabled) private var enabled
        @State private var hovered = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 12)
            let highlighted = enabled && (hovered || pressed)
            label
                .padding(.horizontal, Spacing.md)
                .padding(.vertical, Spacing.sm)
                .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
                .background {
                    shape.fill(.thinMaterial).overlay {
                        shape.fill(
                            Color.accentColor.opacity(
                                enabled && pressed ? 0.18 : highlighted ? 0.11 : primary ? 0.06 : 0))
                    }
                }
                .overlay {
                    shape.strokeBorder(
                        highlighted || primary
                            ? Color.accentColor.opacity(highlighted ? 0.52 : 0.28)
                            : Color.primary.opacity(0.15))
                }
                .contentShape(shape)
                .opacity(enabled ? 1 : 0.55)
                .scaleEffect(pressed && enabled && !reduceMotion ? 0.98 : 1)
                .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: pressed)
                .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: highlighted)
                .onHover { hovered = $0 }
        }
    }
}
