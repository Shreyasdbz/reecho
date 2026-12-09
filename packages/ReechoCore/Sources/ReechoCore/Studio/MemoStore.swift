// Stores one recording per directory. Private local drafts survive a quit or unavailable library.

#if os(macOS)
    import AVFoundation
    import Darwin
    import Foundation

    public enum MeetingOrigin: String, Codable, Sendable { case recorded, detected, selected }

    /// The identity and creation time travel with a voice memo to other Macs.
    public struct VoiceMemo: Codable, Identifiable, Hashable, Sendable {
        public let id: UUID
        public let createdAt: Date
        /// Seconds of recorded audio, if saved at publication or measured from a local copy.
        public fileprivate(set) var duration: TimeInterval?
        public let speakerAnalysisRequested: Bool?
        private let screenRecording: Bool?
        /// Screen recordings have a local movie alongside any derived transcript and audio.
        public var isScreenRecording: Bool { screenRecording == true }
        public fileprivate(set) var meetingOrigin: MeetingOrigin?
        public fileprivate(set) var classificationLocked: Bool?
        public fileprivate(set) var sharingOverride: Bool?
        public var sharedWithAuthorizedAssistants: Bool {
            meetingOrigin != nil && (sharingOverride ?? (meetingOrigin == .recorded))
        }
        public fileprivate(set) var customTitle: String?
        fileprivate var pinned: Bool?

        /// Whether this recording is kept at the top of Studio. Older manifests are unpinned.
        public var isPinned: Bool { pinned ?? false }

        /// An unnamed recording follows the user’s current locale and time zone.
        public var displayTitle: String {
            customTitle ?? createdAt.formatted(date: .abbreviated, time: .shortened)
        }

        public init(
            id: UUID = UUID(), createdAt: Date = Date(), duration: TimeInterval? = nil, meetingTitle: String? = nil,
            speakers: Bool = false, sharingOverride: Bool? = nil, screenRecording: Bool = false
        ) {
            self.id = id
            self.createdAt = createdAt
            self.duration = duration
            self.speakerAnalysisRequested = speakers ? true : nil
            self.screenRecording = screenRecording ? true : nil
            self.meetingOrigin = meetingTitle == nil ? nil : .recorded
            self.sharingOverride = sharingOverride
            self.customTitle = meetingTitle.flatMap { $0.isEmpty ? nil : $0 }
        }
    }

    /// A draft has audio on this Mac and has not yet been published into its chosen library.
    public struct MemoEntry: Identifiable, Hashable, Sendable {
        public let memo: VoiceMemo
        public let isDraft: Bool
        public let preview: String?
        public let notesPreview: String?
        public let summaryPreview: String?
        /// Why caption files cannot be exported using the locally available transcript.
        public let captionExportUnavailable: CaptionExport.Unavailable?
        public let captionedVideoUnavailable: CaptionedVideo.Unavailable?
        public var id: UUID { memo.id }

        public init(
            memo: VoiceMemo, isDraft: Bool, preview: String? = nil, notesPreview: String? = nil,
            summaryPreview: String? = nil, captionExportUnavailable: CaptionExport.Unavailable? = nil,
            captionedVideoUnavailable: CaptionedVideo.Unavailable? = nil
        ) {
            self.memo = memo
            self.isDraft = isDraft
            self.preview = preview
            self.notesPreview = notesPreview
            self.summaryPreview = summaryPreview
            self.captionExportUnavailable = captionExportUnavailable
            self.captionedVideoUnavailable =
                !memo.isScreenRecording ? .audioOnly : isDraft ? .draft : captionedVideoUnavailable
        }

        public var subtitle: String {
            summaryPreview ?? preview
                ?? (isDraft ? "Recovered recording" : memo.isScreenRecording ? "Screen recording" : "Audio recording")
        }

        /// Matches all query words against the title and downloaded excerpts, without opening the recording.
        public func matchesSearch(_ query: String) -> Bool {
            query.split(whereSeparator: \.isWhitespace).allSatisfy { word in
                [memo.displayTitle, preview, notesPreview].compactMap { $0 }.contains {
                    $0.range(of: word, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]) != nil
                }
            }
        }
    }

    /// A catalog can show its readable memos even if one item's metadata is still in iCloud.
    public struct MemoCatalog: Sendable {
        public var entries: [MemoEntry] = []
        public var warnings: [String] = []
    }

    /// File operations run off the main actor; sync-provider coordination never blocks the recorder.
    public struct MemoStore: Equatable, Sendable {
        private let library: URL
        private let libraryID: UUID
        private let drafts: URL
        private let ownerOnly: Bool
        private var collection: URL { library.appendingPathComponent("Memos", isDirectory: true) }

        public init(library: URL, drafts: URL) throws {
            try self.init(library: library, identity: LibraryFolderStore.identifier(at: library), drafts: drafts)
        }

        /// Uses the already resolved selection. Each subsequent disk transaction validates that identity.
        public init(library: URL, identity: UUID, drafts: URL, ownerOnly: Bool = false) {
            self.library = library
            libraryID = identity
            self.drafts = drafts.appendingPathComponent(identity.uuidString, isDirectory: true)
            self.ownerOnly = ownerOnly
        }

        /// Starts an unpublished memo in local storage. The recorder writes directly to the returned URL.
        public func begin(_ memo: VoiceMemo) throws -> URL {
            if memo.isScreenRecording, !ownerOnly { throw MemoError.screenRecordingRequiresLocalLibrary }
            try ensureCollection()
            try FileManager.default.createDirectory(
                at: drafts, withIntermediateDirectories: true,
                attributes: ownerOnly ? StudioFilePermissions.directory : nil)
            let directory = folder(memo.id, in: drafts)
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: false,
                attributes: ownerOnly ? StudioFilePermissions.directory : nil)
            do {
                try write(JSONEncoder().encode(memo), to: directory.appendingPathComponent("memo.json"))
                return directory.appendingPathComponent(mediaFilename(for: memo))
            } catch {
                try? FileManager.default.removeItem(at: directory)
                throw error
            }
        }

        /// Call only when capture failed before starting. Completed and interrupted audio must be retained.
        public func discardUnstarted(_ memo: VoiceMemo) throws {
            try FileManager.default.removeItem(at: folder(memo.id, in: drafts))
        }

        /// Publishes the captured media, then removes the local draft. Retrying a completed copy is idempotent.
        public func publish(_ memo: VoiceMemo) throws {
            if memo.isScreenRecording, !ownerOnly { throw MemoError.screenRecordingRequiresLocalLibrary }
            try ensureCollection()
            let source = folder(memo.id, in: drafts)
            try requireDirectory(source)
            let target = folder(memo.id, in: collection)
            let media = mediaFilename(for: memo)
            try LibraryFileAccess.write(at: target) { destination in
                if FileManager.default.fileExists(atPath: destination.path) {
                    // A crash may have happened between rename and draft removal. Only discard a duplicate.
                    try requireDirectory(destination)
                    let published = try member(media, in: destination)
                    let original = try member(media, in: source)
                    guard FileManager.default.contentsEqual(atPath: published.path, andPath: original.path) else {
                        throw MemoError.conflict
                    }
                } else {
                    _ = try member(media, in: source)
                    let replacement = try FileManager.default.url(
                        for: .itemReplacementDirectory, in: .userDomainMask,
                        appropriateFor: destination.deletingLastPathComponent(), create: true)
                    defer { try? FileManager.default.removeItem(at: replacement) }
                    let staged = replacement.appendingPathComponent(memo.id.uuidString, isDirectory: true)
                    try FileManager.default.copyItem(at: source, to: staged)
                    if !memo.isScreenRecording, let duration = audioDuration(at: try member(media, in: staged)) {
                        var metadata = memo
                        metadata.duration = duration
                        try write(JSONEncoder().encode(metadata), to: staged.appendingPathComponent("memo.json"))
                    }
                    if ownerOnly { try StudioFilePermissions.protectTree(staged) }
                    try FileManager.default.moveItem(at: staged, to: destination)
                }
            }
            try FileManager.default.removeItem(at: source)
        }

        private func mediaFilename(for memo: VoiceMemo) -> String {
            memo.isScreenRecording ? "recording.mov" : "recording.caf"
        }

        /// Restricts the writer-created draft movie itself in addition to its private parent.
        public func protectScreenRecordingDraft(_ memo: VoiceMemo) throws {
            guard memo.isScreenRecording, ownerOnly else { throw MemoError.invalidMemo }
            let directory = folder(memo.id, in: drafts)
            try requireDirectory(directory)
            try StudioFilePermissions.protect(member(mediaFilename(for: memo), in: directory))
        }

        /// Opens the private movie for playback, including in a recovered local draft.
        public func readVideo<T>(_ entry: MemoEntry, _ open: (URL) throws -> T) throws -> T {
            guard entry.memo.isScreenRecording, ownerOnly else { throw MemoError.invalidMemo }
            let directory = try entry.isDraft ? folder(entry.id, in: drafts) : publishedDirectory(entry.id)
            try requireDirectory(directory)
            return try LibraryFileAccess.read(at: directory.appendingPathComponent(mediaFilename(for: entry.memo))) {
                try requireRegularFile($0)
                return try open($0)
            }
        }

        /// A video export must be a separate file, not a change to any Studio package.
        public func validateVideoExportDestination(_ url: URL) throws {
            let parent = url.deletingLastPathComponent().standardizedFileURL.resolvingSymlinksInPath()
            let path = parent.appendingPathComponent(url.lastPathComponent).pathComponents
            for root in [library, drafts.deletingLastPathComponent()] {
                let components = root.standardizedFileURL.resolvingSymlinksInPath().pathComponents
                guard !path.starts(with: components, by: { $0.caseInsensitiveCompare($1) == .orderedSame }) else {
                    throw CocoaError(
                        .fileWriteInvalidFileName,
                        userInfo: [NSLocalizedDescriptionKey: "Choose a location outside the Studio library."])
                }
            }
        }

        /// Derives the existing transcription pipeline's audio input without changing the saved movie.
        public func prepareScreenAudio(_ entry: MemoEntry) throws {
            guard entry.memo.isScreenRecording, !entry.isDraft, ownerOnly else { throw MemoError.invalidMemo }
            let directory = try publishedDirectory(entry.id)
            try LibraryFileAccess.write(at: directory.appendingPathComponent("recording.caf")) { audio in
                if try fileExists(at: audio) {
                    try requireRegularFile(audio)
                    return
                }
                let movie = try member(mediaFilename(for: entry.memo), in: directory)
                let temporary = directory.appendingPathComponent(".audio-\(UUID().uuidString).caf")
                defer { try? FileManager.default.removeItem(at: temporary) }
                try MeetingAudioImport.copy(from: movie, to: temporary)
                try StudioFilePermissions.protect(temporary)
                try FileManager.default.moveItem(at: temporary, to: audio)
            }
        }

        /// Reads manifests and resident previews without fetching audio. Failed publications appear as local drafts.
        public func catalog() throws -> MemoCatalog {
            try catalog(publishedMeetingsOnly: false)
        }

        /// Reads only published meeting manifests. The assistant has no access to drafts or memo previews.
        public func publishedMeetings() throws -> [VoiceMemo] {
            try catalog(publishedMeetingsOnly: true).entries.map(\.memo)
        }

        private func catalog(publishedMeetingsOnly: Bool) throws -> MemoCatalog {
            var catalog = MemoCatalog()
            if publishedMeetingsOnly {
                try verifyLibrary()
                guard FileManager.default.fileExists(atPath: collection.path) else { return catalog }
                try requireDirectory(collection)
            } else {
                try ensureCollection()
            }
            for (parent, isDraft) in [(collection, false), (drafts, true)] {
                if isDraft && publishedMeetingsOnly { continue }
                if isDraft && !FileManager.default.fileExists(atPath: parent.path) { continue }
                let directories = try LibraryFileAccess.read(at: parent) { url in
                    try FileManager.default.contentsOfDirectory(
                        at: url, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                        options: .skipsHiddenFiles)
                }
                for directory in directories {
                    guard let id = UUID(uuidString: directory.lastPathComponent) else { continue }
                    do {
                        try requireDirectory(directory)
                        let metadata = directory.appendingPathComponent("memo.json")
                        var memo = try LibraryFileAccess.read(at: metadata) { url in
                            try requireRegularFile(url)
                            return try JSONDecoder().decode(VoiceMemo.self, from: Data(contentsOf: url))
                        }
                        guard memo.id == id else { throw MemoError.invalidMemo }
                        if publishedMeetingsOnly && !memo.sharedWithAuthorizedAssistants { continue }
                        // Prefer the draft on a publish conflict so its original audio remains actionable.
                        if isDraft { catalog.entries.removeAll { $0.id == id } }
                        let includePreviews = !isDraft && !publishedMeetingsOnly
                        if includePreviews && memo.duration == nil {
                            memo.duration = localAudioDuration(at: directory.appendingPathComponent("recording.caf"))
                        }
                        let preview =
                            includePreviews
                            ? localPreview(at: directory.appendingPathComponent("transcript.txt"), limit: 64) : nil
                        let notesPreview =
                            includePreviews
                            ? localPreview(at: directory.appendingPathComponent("notes.txt"), limit: 256) : nil
                        let summaryPreview = includePreviews ? localSummaryPreview(in: directory, memo: memo) : nil
                        let captionsUnavailable = includePreviews ? localCaptionAvailability(in: directory) : nil
                        let videoUnavailable: CaptionedVideo.Unavailable?
                        if includePreviews, memo.isScreenRecording {
                            videoUnavailable = CaptionedVideo.unavailable(
                                isScreenRecording: true, isDraft: false,
                                hasVideo: ownerOnly && (try? member("recording.mov", in: directory)) != nil
                            ) { try passages(id) ?? [] }
                        } else {
                            videoUnavailable = nil
                        }
                        catalog.entries.append(
                            MemoEntry(
                                memo: memo, isDraft: isDraft, preview: preview, notesPreview: notesPreview,
                                summaryPreview: summaryPreview, captionExportUnavailable: captionsUnavailable,
                                captionedVideoUnavailable: videoUnavailable))
                    } catch {
                        catalog.warnings.append(error.localizedDescription)
                    }
                }
            }
            catalog.entries.sort { ($0.memo.createdAt, $0.id.uuidString) > ($1.memo.createdAt, $1.id.uuidString) }
            return catalog
        }

        /// Opens the file while coordinated. Players and readers can retain their open file descriptors.
        public func readAudio<T>(_ entry: MemoEntry, _ open: (URL) throws -> T) throws -> T {
            let directory = folder(entry.id, in: entry.isDraft ? drafts : collection)
            if !entry.isDraft {
                try verifyLibrary()
                try requireDirectory(collection)
            }
            try requireDirectory(directory)
            return try LibraryFileAccess.read(at: directory.appendingPathComponent("recording.caf")) { url in
                try requireRegularFile(url)
                return try open(url)
            }
        }

        /// A nil transcript can be retried. An empty transcript means the engine found no speech.
        public func transcript(_ id: UUID) throws -> String? {
            try verifyLibrary()
            try requireDirectory(collection)
            let directory = folder(id, in: collection)
            try requireDirectory(directory)
            let url = directory.appendingPathComponent("transcript.txt")
            guard
                FileManager.default.fileExists(atPath: url.path)
                    || FileManager.default.fileExists(
                        atPath: directory.appendingPathComponent(".transcript.txt.icloud").path)
            else { return nil }
            return try LibraryFileAccess.read(at: url) { url in
                try requireRegularFile(url)
                return try String(contentsOf: url, encoding: .utf8)
            }
        }

        /// Publishes a complete transcript without recreating a deleted memo or overwriting a synced edit.
        public func saveTranscript(_ text: String, for id: UUID) throws {
            try verifyLibrary()
            try requireDirectory(collection)
            let directory = folder(id, in: collection)
            try requireDirectory(directory)
            try LibraryFileAccess.write(at: directory.appendingPathComponent("transcript.txt")) { url in
                guard !FileManager.default.fileExists(atPath: url.path),
                    !FileManager.default.fileExists(
                        atPath: directory.appendingPathComponent(".transcript.txt.icloud").path)
                else { return }
                try write(Data(text.utf8), to: url)
            }
        }

        /// Timings are optional for recordings saved by an earlier build.
        public func passages(_ id: UUID) throws -> [MemoPassage]? {
            let directory = try publishedDirectory(id)
            let url = directory.appendingPathComponent("passages.json")
            guard
                FileManager.default.fileExists(atPath: url.path)
                    || FileManager.default.fileExists(
                        atPath: directory.appendingPathComponent(".passages.json.icloud").path)
            else { return nil }
            return try LibraryFileAccess.read(at: url) { url in
                try requireRegularFile(url)
                return try JSONDecoder().decode([MemoPassage].self, from: Data(contentsOf: url))
            }
        }

        /// Saves new timings without replacing existing passages, except an empty list when explicitly requested.
        public func savePassages(_ passages: [MemoPassage], for id: UUID, replacingEmpty: Bool = false) throws {
            let directory = try publishedDirectory(id)
            try LibraryFileAccess.write(at: directory.appendingPathComponent("passages.json")) { url in
                if FileManager.default.fileExists(atPath: url.path) {
                    guard replacingEmpty else { return }
                    try requireRegularFile(url)
                    guard try JSONDecoder().decode([MemoPassage].self, from: Data(contentsOf: url)).isEmpty else {
                        return
                    }
                }
                try write(JSONEncoder().encode(passages), to: url)
            }
        }

        /// Use the timed dialogue for speaker attribution, falling back to the original when no label resolves.
        public func attributedTranscript(_ id: UUID, original: String, turns: [MeetingTurn]) throws -> String {
            guard !turns.isEmpty, let passages = try passages(id) else { return original }
            let speakers = MeetingTurn.passageSpeakers(for: passages, turns: turns)
            guard speakers.contains(where: { $0 != nil }) else { return original }
            return zip(passages, speakers).map { passage, speaker in
                guard let speaker else { return passage.text }
                let label = speaker.isCorrection ? speaker.name : "\(speaker.name) (estimate)"
                return "\(label): \(passage.text)"
            }.joined(separator: "\n")
        }

        /// Restores only summaries that still belong to the current transcript revision.
        public func summary(_ id: UUID) throws -> StudioSummary? {
            let directory = try publishedDirectory(id)
            guard let sidecar = try summarySidecar(in: directory),
                let source = try summarySource(id, directory: directory)
            else { return nil }
            return StudioSummary(sidecar: sidecar, source: source)
        }

        private func localSummaryPreview(in directory: URL, memo: VoiceMemo) -> String? {
            withLocalFileAccess {
                guard let sidecar = try? summarySidecar(in: directory, coordinated: false),
                    sidecar.version == StudioSummary.Sidecar.currentVersion,
                    let text = try? summaryFile(
                        "transcript.txt", in: directory, coordinated: false,
                        read: {
                            try String(contentsOf: $0, encoding: .utf8)
                        }),
                    let summary = StudioSummary(sidecar: sidecar, source: SummarySource(transcript: text, memo: memo))
                else { return nil }
                return String(summary.paragraph.prefix(96))
            }
        }

        private func localCaptionAvailability(in directory: URL) -> CaptionExport.Unavailable? {
            withLocalFileAccess {
                do {
                    let passages =
                        try summaryFile("passages.json", in: directory, coordinated: false) {
                            try JSONDecoder().decode([MemoPassage].self, from: Data(contentsOf: $0))
                        } ?? []
                    let transcript =
                        passages.allSatisfy { $0.text.allSatisfy(\.isWhitespace) }
                        ? try summaryFile("transcript.txt", in: directory, coordinated: false) {
                            try String(contentsOf: $0, encoding: .utf8)
                        } : nil
                    return CaptionExport.unavailable(transcript: transcript, passages: passages)
                } catch LibraryFolderError.waitingForDownload {
                    return .openRecording
                } catch {
                    return .invalidTimings
                }
            }
        }

        /// Runs inference without holding file coordination, then compares both files before publishing.
        public func generateSummary(
            for id: UUID, using generator: SummaryGenerator, replacingExisting: Bool
        ) async throws -> StudioSummary? {
            let directory = try publishedDirectory(id)
            let previous = try summarySidecar(in: directory)
            guard let source = try summarySource(id, directory: directory) else { return nil }
            if let previous, !replacingExisting, let summary = StudioSummary(sidecar: previous, source: source) {
                return summary
            }
            let summary = try await generator.generate(from: source)
            try verifyLibrary()
            return try LibraryFileAccess.write(at: directory) { folder in
                try Task.checkCancellation()
                try requireDirectory(folder)
                guard try summarySource(id, directory: folder, coordinated: false)?.hash == source.hash else {
                    throw SummaryError.sourceChanged
                }
                guard try summarySidecar(in: folder, coordinated: false) == previous else {
                    throw SummaryError.summaryChanged
                }
                try write(JSONEncoder().encode(summary.sidecar), to: folder.appendingPathComponent("summary.json"))
                return summary
            }
        }

        /// Removes only the currently displayed sidecar, without touching transcript or notes.
        public func deleteSummary(_ summary: StudioSummary, for id: UUID) throws {
            let directory = try publishedDirectory(id)
            try LibraryFileAccess.write(at: directory) { folder in
                guard try summarySidecar(in: folder, coordinated: false) == summary.sidecar else {
                    throw SummaryError.summaryChanged
                }
                try FileManager.default.removeItem(at: folder.appendingPathComponent("summary.json"))
            }
        }

        private func summarySidecar(
            in directory: URL, coordinated: Bool = true
        ) throws -> StudioSummary.Sidecar? {
            try summaryFile("summary.json", in: directory, coordinated: coordinated) {
                try JSONDecoder().decode(StudioSummary.Sidecar.self, from: Data(contentsOf: $0))
            }
        }

        private func summarySource(
            _ id: UUID, directory: URL, coordinated: Bool = true
        ) throws -> SummarySource? {
            guard
                let text = try summaryFile(
                    "transcript.txt", in: directory, coordinated: coordinated,
                    read: {
                        try String(contentsOf: $0, encoding: .utf8)
                    }), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else { return nil }
            let memo = try summaryFile("memo.json", in: directory, coordinated: coordinated) {
                try JSONDecoder().decode(VoiceMemo.self, from: Data(contentsOf: $0))
            }
            guard let memo, memo.id == id else { throw MemoError.invalidMemo }
            return SummarySource(transcript: text, memo: memo)
        }

        private func summaryFile<T>(
            _ name: String, in directory: URL, coordinated: Bool, read: (URL) throws -> T
        ) throws -> T? {
            let url = directory.appendingPathComponent(name)
            let placeholder = FileManager.default.fileExists(
                atPath: directory.appendingPathComponent(".\(name).icloud").path)
            guard placeholder || FileManager.default.fileExists(atPath: url.path) else { return nil }
            func checkedRead(_ file: URL) throws -> T {
                try requireRegularFile(file)
                return try read(file)
            }
            if coordinated { return try LibraryFileAccess.read(at: url, checkedRead) }
            if placeholder { throw LibraryFolderError.waitingForDownload }
            if FileManager.default.isUbiquitousItem(at: url) {
                let values = try url.resourceValues(forKeys: [
                    .ubiquitousItemDownloadingStatusKey, .ubiquitousItemHasUnresolvedConflictsKey,
                ])
                try LibraryFileAccess.ensureResident(
                    status: values.ubiquitousItemDownloadingStatus,
                    conflict: values.ubiquitousItemHasUnresolvedConflicts == true
                ) { throw LibraryFolderError.waitingForDownload }
            }
            return try checkedRead(url)
        }

        private func publishedDirectory(_ id: UUID) throws -> URL {
            try verifyLibrary()
            try requireDirectory(collection)
            let directory = folder(id, in: collection)
            try requireDirectory(directory)
            return directory
        }

        /// Renames the selected published recording in place. Clearing the title restores its original label.
        public func rename(_ memo: VoiceMemo, to title: String) throws {
            try updateMetadata(memo.id) { saved in
                guard saved.customTitle == memo.customTitle else { throw MemoError.titleChanged }
                let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
                guard name.count <= 200 else { throw MemoError.longTitle }
                saved.customTitle = name.isEmpty ? nil : name
            }
        }

        /// A manual correction survives a later speaker analysis, including a correction back to an ordinary memo.
        public func classifyAsMeeting(_ isMeeting: Bool, for id: UUID) throws {
            try updateMetadata(id) { memo in
                memo.meetingOrigin = isMeeting ? .selected : nil
                memo.classificationLocked = true
                memo.sharingOverride = false
            }
        }

        public func setAssistantSharing(_ allowed: Bool, for id: UUID) throws {
            try updateMetadata(id) { saved in
                guard saved.meetingOrigin != nil else { throw MemoError.invalidMemo }
                saved.sharingOverride = allowed
            }
        }

        /// Updates the published recording's pin without overwriting other manifest fields.
        public func setPinned(_ pinned: Bool, for id: UUID) throws {
            try updateMetadata(id) { $0.pinned = pinned ? true : nil }
        }

        private func updateMetadata(_ id: UUID, edit: (inout VoiceMemo) throws -> Void) throws {
            let directory = try publishedDirectory(id)
            try LibraryFileAccess.write(at: directory.appendingPathComponent("memo.json")) { url in
                try requireRegularFile(url)
                var saved = try JSONDecoder().decode(VoiceMemo.self, from: Data(contentsOf: url))
                guard saved.id == id else { throw MemoError.invalidMemo }
                try edit(&saved)
                try write(JSONEncoder().encode(saved), to: url)
            }
        }

        /// Resolves a meeting by UUID. A guessed voice-memo ID is never a valid transcript capability.
        public func meetingTranscript(_ id: UUID) throws -> String? {
            _ = try meetingDirectory(id)
            return try transcript(id)
        }

        /// Speaker numbers are scoped to this recording. No voice embeddings enter the library.
        public func speakerTurns(_ id: UUID) throws -> [MeetingTurn]? {
            let url = try publishedDirectory(id).appendingPathComponent("speaker-turns.json")
            guard try fileExists(at: url) || fileExists(at: speakerTurnsPlaceholder(for: url)) else { return nil }
            return try LibraryFileAccess.read(at: url) { url in
                try requireRegularFile(url)
                return try JSONDecoder().decode([MeetingTurn].self, from: Data(contentsOf: url))
            }
        }

        private func fileExists(at url: URL) throws -> Bool {
            do {
                _ = try FileManager.default.attributesOfItem(atPath: url.path)
                return true
            } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
                return false
            }
        }

        private func speakerTurnsPlaceholder(for url: URL) -> URL {
            url.deletingLastPathComponent().appendingPathComponent(".speaker-turns.json.icloud")
        }

        /// Compare the snapshot the editor opened before replacing any turns or speaker names.
        private func editTurns(
            for id: UUID, _ edit: ([MeetingTurn]?) throws -> [MeetingTurn]
        ) throws -> [MeetingTurn] {
            let url = try publishedDirectory(id).appendingPathComponent("speaker-turns.json")
            return try LibraryFileAccess.write(at: url) { file in
                var previous: [MeetingTurn]?
                if try fileExists(at: file) {
                    try requireRegularFile(file)
                    previous = try JSONDecoder().decode([MeetingTurn].self, from: Data(contentsOf: file))
                } else if try fileExists(at: speakerTurnsPlaceholder(for: file)) {
                    throw LibraryFolderError.waitingForDownload
                }
                let updated = try edit(previous)
                try write(JSONEncoder().encode(updated), to: file)
                return updated
            }
        }

        /// Rename all occurrences of a per-recording speaker, including explicit passage assignments.
        public func renameSpeaker(
            _ number: Int, to input: String, in id: UUID, replacing snapshot: [MeetingTurn], exactSnapshot: Bool = false
        ) throws -> [MeetingTurn] {
            let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
            guard name.count <= 100, name.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil
            else { throw MemoError.invalidSpeakerName }
            return try editTurns(for: id) { stored in
                let current = stored ?? []
                let original = snapshot.filter { $0.speaker == number }
                guard !original.isEmpty,
                    exactSnapshot ? current == snapshot : current.filter({ $0.speaker == number }) == original
                else { throw MemoError.speakersChanged }
                return current.map { $0.speaker == number ? $0.named(name.isEmpty ? nil : name) : $0 }
            }
        }

        /// Combine two speaker IDs, keeping the destination label.
        public func mergeSpeaker(
            _ source: Int, into destination: Int, in id: UUID, replacing snapshot: [MeetingTurn]
        ) throws -> [MeetingTurn] {
            try editTurns(for: id) { stored in
                let current = stored ?? []
                let names = MeetingTurn.displayNames(in: current)
                guard current == snapshot, source != destination,
                    names[source] != nil, names[destination] != nil
                else { throw MemoError.speakersChanged }
                let name = MeetingTurn.speakerNames(in: current)[destination]
                return current.map { $0.speaker == source ? $0.assigned(to: destination, name: name) : $0 }
            }
        }

        /// Set the speaker for exactly one saved passage. Pass nil to create a new speaker ID.
        public func changeSpeaker(
            at index: Int, passage: MemoPassage, to destination: Int?, in id: UUID, replacing snapshot: [MeetingTurn]
        ) throws -> [MeetingTurn] {
            guard let passages = try passages(id), passages.indices.contains(index), passages[index] == passage
            else { throw MemoError.speakersChanged }
            return try editTurns(for: id) { stored in
                let current = stored ?? []
                guard current == snapshot else { throw MemoError.speakersChanged }
                let names = MeetingTurn.displayNames(in: current)
                let number: Int
                if let destination {
                    guard names[destination] != nil else { throw MemoError.speakersChanged }
                    number = destination
                } else {
                    let (next, overflow) = (names.keys.max() ?? 0).addingReportingOverflow(1)
                    guard !overflow else { throw MemoError.invalidMemo }
                    number = next
                }
                let name = MeetingTurn.speakerNames(in: current)[number]
                let correction = MeetingTurn(
                    speaker: number, start: passage.start, end: passage.end, passageIndex: index
                ).named(name)
                return current.filter { $0.passageIndex != index } + [correction]
            }
        }

        /// Restore an exact correction snapshot for Undo or Redo without reclassifying the recording.
        public func restoreSpeakerTurns(
            _ turns: [MeetingTurn], for id: UUID, replacing snapshot: [MeetingTurn]
        ) throws {
            _ = try editTurns(for: id) { current in
                guard (current ?? []) == snapshot else { throw MemoError.speakersChanged }
                return turns
            }
        }

        @discardableResult
        public func saveSpeakerTurns(
            _ turns: [MeetingTurn], for id: UUID, replacing snapshot: [MeetingTurn]? = nil
        ) throws -> [MeetingTurn] {
            let saved = try editTurns(for: id) { previous in
                guard previous == snapshot else { throw MemoError.speakersChanged }
                return MeetingTurn.carryingNames(from: previous ?? [], to: turns)
            }
            if MeetingTurn.hasMultipleSpeakers(turns) {
                try updateMetadata(id) {
                    if $0.meetingOrigin == nil && $0.classificationLocked != true { $0.meetingOrigin = .detected }
                }
            }
            return saved
        }

        /// Notes are edited independently of recognition. Compare the original text before replacing a synced edit.
        public func meetingNotes(_ id: UUID) throws -> String {
            let directory = try publishedDirectory(id)
            let url = directory.appendingPathComponent("notes.txt")
            guard
                FileManager.default.fileExists(atPath: url.path)
                    || FileManager.default.fileExists(
                        atPath: directory.appendingPathComponent(".notes.txt.icloud").path)
            else { return "" }
            return try LibraryFileAccess.read(at: url) { file in
                try requireRegularFile(file)
                return try String(contentsOf: file, encoding: .utf8)
            }
        }

        public func saveMeetingNotes(_ text: String, replacing original: String, for id: UUID) throws {
            let directory = try publishedDirectory(id)
            try LibraryFileAccess.write(at: directory) { folder in
                try requireDirectory(folder)
                let url = folder.appendingPathComponent("notes.txt")
                let exists = FileManager.default.fileExists(atPath: url.path)
                if exists { try requireRegularFile(url) }
                if FileManager.default.fileExists(atPath: folder.appendingPathComponent(".notes.txt.icloud").path) {
                    throw LibraryFolderError.waitingForDownload
                }
                guard (exists ? try String(contentsOf: url, encoding: .utf8) : "") == original else {
                    throw MemoError.notesChanged
                }
                try write(Data(text.utf8), to: url)
            }
        }

        private func meetingDirectory(_ id: UUID) throws -> URL {
            try verifyLibrary()
            try requireDirectory(collection)
            let directory = folder(id, in: collection)
            try requireDirectory(directory)
            let memo = try LibraryFileAccess.read(at: directory.appendingPathComponent("memo.json")) { url in
                try requireRegularFile(url)
                return try JSONDecoder().decode(VoiceMemo.self, from: Data(contentsOf: url))
            }
            guard memo.id == id, memo.sharedWithAuthorizedAssistants else { throw MemoError.invalidMemo }
            return directory
        }

        /// Removes the chosen memo including its audio and transcript.
        public func delete(_ entry: MemoEntry) throws {
            if !entry.isDraft {
                try verifyLibrary()
                try requireDirectory(collection)
            }
            let url = folder(entry.id, in: entry.isDraft ? drafts : collection)
            try requireDirectory(url)
            try LibraryFileAccess.write(at: url, options: .forDeleting) { try FileManager.default.removeItem(at: $0) }
        }

        /// Read only the opening text of resident documents without hydrating remote files.
        private func localPreview(at url: URL, limit: Int) -> String? {
            withLocalFileAccess { readLocalPreview(at: url, limit: limit) }
        }

        private func localAudioDuration(at url: URL) -> TimeInterval? {
            withLocalFileAccess {
                guard canPreview(at: url) else { return nil }
                var file = stat()
                let status = url.withUnsafeFileSystemRepresentation { $0.map { lstat($0, &file) } ?? -1 }
                guard status == 0, file.st_mode & S_IFMT == S_IFREG, Self.hasLocalContents(flags: file.st_flags)
                else { return nil }
                return audioDuration(at: url)
            }
        }

        private func audioDuration(at url: URL) -> TimeInterval? {
            guard let file = try? AVAudioFile(forReading: url), file.fileFormat.sampleRate > 0 else { return nil }
            let duration = Double(file.length) / file.fileFormat.sampleRate
            return duration.isFinite && duration > 0 ? duration : nil
        }

        private func withLocalFileAccess<T>(_ read: () -> T?) -> T? {
            let policy = IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES
            let scope = IOPOL_SCOPE_THREAD
            let previous = getiopolicy_np(policy, scope)
            guard previous >= 0, setiopolicy_np(policy, scope, IOPOL_MATERIALIZE_DATALESS_FILES_OFF) == 0 else {
                return nil
            }
            defer { _ = setiopolicy_np(policy, scope, previous) }
            return read()
        }

        private func readLocalPreview(at url: URL, limit: Int) -> String? {
            guard canPreview(at: url) else { return nil }

            // Read the atomically replaced file directly; coordinated reads can request a download.
            let descriptor = url.withUnsafeFileSystemRepresentation { path in
                path.map { Darwin.open($0, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC) } ?? -1
            }
            guard descriptor >= 0 else { return nil }
            let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
            defer { try? handle.close() }
            var file = stat()
            guard fstat(descriptor, &file) == 0, file.st_mode & S_IFMT == S_IFREG,
                Self.hasLocalContents(flags: file.st_flags),
                let data = try? handle.read(upToCount: limit * 4)
            else { return nil }
            let excerpt = String(decoding: data, as: UTF8.self).prefix(limit)
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return excerpt.isEmpty ? nil : excerpt
        }

        private func canPreview(at url: URL) -> Bool {
            guard
                let info = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey])
            else { return false }
            return Self.canPreview(
                ubiquitous: info.isUbiquitousItem == true, status: info.ubiquitousItemDownloadingStatus)
        }

        static func canPreview(ubiquitous: Bool, status: URLUbiquitousItemDownloadingStatus?) -> Bool {
            status == .current || (!ubiquitous && status == nil)
        }

        static func hasLocalContents(flags: UInt32) -> Bool {
            flags & UInt32(SF_DATALESS) == 0
        }

        private func verifyLibrary() throws {
            try requireDirectory(library)
            guard try LibraryFolderStore.identifier(at: library) == libraryID else {
                throw LibraryFolderError.changedLibrary
            }
        }

        private func ensureCollection() throws {
            try verifyLibrary()
            if FileManager.default.fileExists(atPath: collection.path) {
                try requireDirectory(collection)
                return
            }
            try LibraryFileAccess.write(at: collection) { url in
                if !FileManager.default.fileExists(atPath: url.path) {
                    try FileManager.default.createDirectory(
                        at: url, withIntermediateDirectories: false,
                        attributes: ownerOnly ? StudioFilePermissions.directory : nil)
                }
                try requireDirectory(url)
            }
        }

        private func write(_ data: Data, to url: URL) throws {
            try data.write(to: url, options: .atomic)
            if ownerOnly { try StudioFilePermissions.protect(url) }
        }

        private func folder(_ id: UUID, in parent: URL) -> URL {
            parent.appendingPathComponent(id.uuidString, isDirectory: true)
        }

        private func member(_ name: String, in directory: URL) throws -> URL {
            let url = directory.appendingPathComponent(name)
            try requireRegularFile(url)
            return url
        }

        private func requireDirectory(_ url: URL) throws {
            let info = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard info.isDirectory == true, info.isSymbolicLink != true else { throw MemoError.invalidMemo }
        }

        private func requireRegularFile(_ url: URL) throws {
            let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard info.isRegularFile == true, info.isSymbolicLink != true else { throw MemoError.invalidMemo }
        }
    }

    /// Errors that can be shown directly in Studio.
    public enum MemoError: LocalizedError {
        case conflict, invalidMemo, invalidAudio, cannotRecord, notesChanged, titleChanged, longTitle

        case speakersChanged, invalidSpeakerName, screenRecordingRequiresLocalLibrary

        public var errorDescription: String? {
            switch self {
            case .speakersChanged: "Speaker details changed. Reopen the recording to see the latest labels."
            case .invalidSpeakerName: "Use a single line of up to 100 characters for a speaker’s name."
            case .screenRecordingRequiresLocalLibrary: "Choose On This Mac to record your screen. Video is not synced."
            case .titleChanged: "This recording was renamed in the library. Reopen it before renaming it again."
            case .longTitle: "Use a title of 200 characters or fewer."
            case .notesChanged: "These notes changed in the library. Copy your edits before reopening the notes."
            case .conflict: "Another recording already uses this memo’s ID. Your original is still on this Mac."
            case .invalidMemo: "This memo contains unreadable or unexpected files."
            case .invalidAudio: "The recording could not be read. Its audio has been kept."
            case .cannotRecord: "Recording could not start. Check your microphone in System Settings and try again."
            }
        }
    }
#endif
