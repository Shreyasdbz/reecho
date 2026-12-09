// Exercises draft recovery, independent audio/transcript persistence, and bounded transcription with real PCM files.

#if os(macOS)
    import AVFoundation
    import Darwin
    import Foundation
    import Testing

    @testable import ReechoCore

    private struct MemoFixture {
        let library: URL
        let drafts: URL
        let store: MemoStore

        init(_ temporary: TemporaryDatabase, ownerOnly: Bool = false) throws {
            library = temporary.directory.appendingPathComponent("Library")
            drafts = temporary.directory.appendingPathComponent("Drafts")
            try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
            let id = try LibraryFolderStore.initializeIdentity(at: library)
            store = MemoStore(library: library, identity: id, drafts: drafts, ownerOnly: ownerOnly)
        }

        func record(_ memo: VoiceMemo, frames: Int = 3_450) throws -> URL {
            let url = try store.begin(memo)
            let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
            let file = try AVAudioFile(forWriting: url, settings: format.settings)
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: UInt32(frames)))
            buffer.frameLength = UInt32(frames)
            let channel = try #require(buffer.floatChannelData?[0])
            for index in 0..<frames { channel[index] = Float(index) / Float(frames) }
            try file.write(from: buffer)
            return url
        }

        func folder(_ memo: VoiceMemo) -> URL { library.appendingPathComponent("Memos/\(memo.id.uuidString)") }
    }

    @Suite struct MemoTests {
        private let tmp = TemporaryDatabase()

        @Test func screenMovieStaysInAnOwnerOnlyRecoverablePackage() throws {
            let local = try MemoFixture(tmp, ownerOnly: true)
            let memo = VoiceMemo(screenRecording: true)
            let movie = try local.store.begin(memo)
            let footage = Data("invented movie bytes".utf8)
            try footage.write(to: movie)
            try local.store.protectScreenRecordingDraft(memo)
            let draft = try #require(local.store.catalog().entries.first)
            #expect(draft.isDraft && draft.memo.isScreenRecording)
            #expect(draft.captionedVideoUnavailable == .draft)
            #expect(try local.store.readVideo(draft) { try Data(contentsOf: $0) } == footage)
            #expect(try FileManager.default.attributesOfItem(atPath: movie.path)[.posixPermissions] as? Int == 0o600)
            #expect(
                try FileManager.default.attributesOfItem(atPath: movie.deletingLastPathComponent().path)[
                    .posixPermissions]
                    as? Int == 0o700)

            try local.store.publish(memo)
            let saved = try #require(local.store.catalog().entries.first)
            #expect(!saved.isDraft && saved.memo.isScreenRecording)
            #expect(saved.captionedVideoUnavailable == .noTimings)
            #expect(saved.captionExportUnavailable == .noTranscript)
            #expect(try local.store.readVideo(saved) { try Data(contentsOf: $0) } == footage)
            let published = local.folder(memo).appendingPathComponent("recording.mov")
            #expect(
                try FileManager.default.attributesOfItem(atPath: published.path)[.posixPermissions] as? Int == 0o600)
            #expect(try local.store.publishedMeetings().isEmpty)
            try local.store.saveTranscript("The demo begins now.", for: memo.id)
            #expect(try local.store.catalog().entries.first?.captionExportUnavailable == .needsTimings)
            try local.store.savePassages([MemoPassage(start: 0, end: 1, text: "The demo begins now.")], for: memo.id)
            #expect(try local.store.catalog().entries.first?.captionedVideoUnavailable == nil)
            #expect(try local.store.catalog().entries.first?.captionExportUnavailable == nil)
            let copy = local.folder(memo).appendingPathComponent("copy.mp4")
            #expect(throws: CocoaError.self) { try local.store.validateVideoExportDestination(copy) }
            let alias = tmp.directory.appendingPathComponent("Export Alias")
            try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: local.folder(memo))
            #expect(throws: CocoaError.self) {
                try local.store.validateVideoExportDestination(alias.appendingPathComponent("new.mp4"))
            }
            try local.store.classifyAsMeeting(true, for: memo.id)
            #expect(try local.store.publishedMeetings().isEmpty)
            try local.store.setAssistantSharing(true, for: memo.id)
            #expect(try local.store.meetingTranscript(memo.id) == "The demo begins now.")
            try local.store.delete(saved)
            #expect(!FileManager.default.fileExists(atPath: published.path))
            #expect(!FileManager.default.fileExists(atPath: movie.path))
        }

        @Test func rejectsScreenMovieInNonPrivateLibrary() throws {
            let external = try MemoFixture(tmp)
            let memo = VoiceMemo(screenRecording: true)
            #expect(throws: MemoError.screenRecordingRequiresLocalLibrary) { try external.store.begin(memo) }
            #expect(throws: MemoError.screenRecordingRequiresLocalLibrary) { try external.store.publish(memo) }
            #expect(try external.store.catalog().entries.isEmpty)
        }

        @Test func ownerOnlyPublicationAndSubsequentEditsPreservePrivateModes() throws {
            let env = try MemoFixture(tmp, ownerOnly: true)
            let memo = VoiceMemo(meetingTitle: "Review")
            let recording = try env.record(memo)
            func mode(_ url: URL) throws -> Int? {
                try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
            }
            #expect(try mode(recording.deletingLastPathComponent()) == 0o700)
            try env.store.publish(memo)
            try env.store.saveTranscript("First transcript", for: memo.id)
            try env.store.saveTranscript("Second transcript", for: memo.id)
            try env.store.rename(memo, to: "Planning")
            try env.store.saveMeetingNotes("Notes", replacing: "", for: memo.id)
            let folder = env.folder(memo)
            #expect(try mode(folder.deletingLastPathComponent()) == 0o700)
            #expect(try mode(folder) == 0o700)
            for file in ["recording.caf", "memo.json", "transcript.txt", "notes.txt"] {
                #expect(try mode(folder.appending(path: file)) == 0o600)
            }
            #expect(try env.store.transcript(memo.id) == "First transcript")
        }

        @Test func summarySidecarTracksTheTranscriptAndNeverChangesMeetingNotes() async throws {
            let env = try MemoFixture(tmp)
            let memo = VoiceMemo(meetingTitle: "Map review")
            _ = try env.record(memo)
            try env.store.publish(memo)
            try env.store.saveTranscript(summaryFixtureText, for: memo.id)
            try env.store.saveMeetingNotes("Keep this note.", replacing: "", for: memo.id)
            let provider = StubSummaryProvider(id: "mock", availability: .available) { _ in summaryFixtureOutput }
            let generator = SummaryGenerator(providers: [provider])
            #expect(try env.store.summary(memo.id) == nil)
            try Data(#"{"version":1,"providerID":"legacy","createdAt":0,"sourceHash":"legacy","selection":{}}"#.utf8)
                .write(to: env.folder(memo).appendingPathComponent("summary.json"))
            #expect(try env.store.summary(memo.id) == nil)
            let first = try #require(
                await env.store.generateSummary(
                    for: memo.id, using: generator, replacingExisting: false))
            #expect(try env.store.summary(memo.id)?.paragraph == first.paragraph)
            let summarized = try #require(try env.store.catalog().entries.first)
            #expect(summarized.subtitle == summaryFixtureOutput)
            #expect(RecordingFilter.hasSummary.includes(summarized))
            #expect(try env.store.publishedMeetings() == [summarized.memo])
            #expect(try env.store.summary(memo.id)?.createdAt == first.createdAt)
            let kept = try await env.store.generateSummary(for: memo.id, using: generator, replacingExisting: false)
            #expect(kept?.createdAt == first.createdAt)
            try env.store.deleteSummary(first, for: memo.id)
            #expect(try env.store.summary(memo.id) == nil)
            let unsummarized = try #require(try env.store.catalog().entries.first)
            #expect(unsummarized.subtitle == unsummarized.preview)
            #expect(!RecordingFilter.hasSummary.includes(unsummarized))
            _ = try await env.store.generateSummary(for: memo.id, using: generator, replacingExisting: true)
            try Data("The plan changed.".utf8).write(
                to: env.folder(memo).appendingPathComponent("transcript.txt"), options: .atomic)
            #expect(try env.store.summary(memo.id) == nil)
            #expect(try env.store.catalog().entries.first?.summaryPreview == nil)
            #expect(try env.store.meetingNotes(memo.id) == "Keep this note.")
            #expect(try env.store.transcript(memo.id) == "The plan changed.")
        }

        @Test func recordingListSortsAndFiltersBySavedMetadata() {
            let newest = MemoEntry(
                memo: VoiceMemo(createdAt: Date(timeIntervalSince1970: 3), duration: 3, meetingTitle: "Review 2"),
                isDraft: false)
            let longest = MemoEntry(
                memo: VoiceMemo(createdAt: Date(timeIntervalSince1970: 2), duration: 10, meetingTitle: "Review 10"),
                isDraft: false, summaryPreview: "Summary")
            let oldest = MemoEntry(memo: VoiceMemo(createdAt: Date(timeIntervalSince1970: 1)), isDraft: true)
            let entries = [longest, oldest, newest]
            #expect(entries.sorted(by: RecordingSort.newest.orders) == [newest, longest, oldest])
            #expect(entries.sorted(by: RecordingSort.oldest.orders) == [oldest, longest, newest])
            #expect(entries.sorted(by: RecordingSort.longest.orders) == [longest, newest, oldest])
            #expect([longest, newest].sorted(by: RecordingSort.title.orders) == [newest, longest])
            #expect(entries.filter(RecordingFilter.all.includes) == entries)
            #expect(entries.filter(RecordingFilter.memos.includes) == [oldest])
            #expect(entries.filter(RecordingFilter.meetings.includes) == [longest, newest])
            #expect(entries.filter(RecordingFilter.hasSummary.includes) == [longest])
        }

        @Test func pinPersistsInPublishedManifestAndKeepsOtherMetadata() throws {
            let env = try MemoFixture(tmp)
            let memo = VoiceMemo(meetingTitle: "Pin review")
            _ = try env.record(memo)
            try env.store.publish(memo)
            #expect(try env.store.catalog().entries.first?.memo.isPinned == false)
            try env.store.setPinned(true, for: memo.id)
            try env.store.rename(memo, to: "Pinned review")
            let reloaded = try MemoStore(library: env.library, drafts: env.drafts)
            let entry = try #require(reloaded.catalog().entries.first)
            #expect(entry.memo.isPinned)
            #expect(entry.memo.displayTitle == "Pinned review")
            #expect(entry.memo.meetingOrigin == .recorded)
            try reloaded.setPinned(false, for: memo.id)
            #expect(try env.store.catalog().entries.first?.memo.isPinned == false)
        }

        @Test func pinnedSectionsUseTheActiveFilterSearchAndSort() throws {
            let env = try MemoFixture(tmp)
            let recordings = (1...4).map { index in
                VoiceMemo(
                    createdAt: Date(timeIntervalSince1970: Double(index)),
                    meetingTitle: index % 2 == 0 ? "Quarterly review" : nil)
            }
            for memo in recordings {
                _ = try env.record(memo)
                try env.store.publish(memo)
            }
            for memo in recordings.prefix(2) { try env.store.setPinned(true, for: memo.id) }
            let entries = try env.store.catalog().entries
            let newest = RecordingSections(entries, filter: .all, sort: .newest, query: "")
            #expect(newest.pinned.map(\.id) == [recordings[1].id, recordings[0].id])
            #expect(newest.unpinned.map(\.id) == [recordings[3].id, recordings[2].id])
            let oldest = RecordingSections(entries, filter: .all, sort: .oldest, query: "")
            #expect(oldest.pinned.map(\.id) == [recordings[0].id, recordings[1].id])
            #expect(oldest.unpinned.map(\.id) == [recordings[2].id, recordings[3].id])
            let meetings = RecordingSections(entries, filter: .meetings, sort: .newest, query: "")
            #expect(meetings.pinned.map(\.id) == [recordings[1].id])
            #expect(meetings.unpinned.map(\.id) == [recordings[3].id])
            let search = RecordingSections(entries, filter: .all, sort: .newest, query: "quarterly")
            #expect(search.pinned == meetings.pinned)
            #expect(search.unpinned == meetings.unpinned)
        }

        @Test func revealingPublishedRecordingOnlyResetsFiltersThatHideIt() {
            let memo = MemoEntry(memo: VoiceMemo(), isDraft: false)
            let meeting = MemoEntry(memo: VoiceMemo(meetingTitle: "Review"), isDraft: false)
            let summarized = MemoEntry(memo: VoiceMemo(), isDraft: false, summaryPreview: "Summary")

            #expect(RecordingFilter.all.revealing(memo) == .all)
            #expect(RecordingFilter.memos.revealing(memo) == .memos)
            #expect(RecordingFilter.meetings.revealing(meeting) == .meetings)
            #expect(RecordingFilter.hasSummary.revealing(summarized) == .hasSummary)
            #expect(RecordingFilter.meetings.revealing(memo) == .all)
            #expect(RecordingFilter.memos.revealing(meeting) == .all)
            #expect(RecordingFilter.hasSummary.revealing(memo) == .all)
        }

        @Test func recordingVisibilityRequiresBothFilterAndSearchToMatch() {
            let meeting = MemoEntry(memo: VoiceMemo(meetingTitle: "Quarterly review"), isDraft: false)

            #expect(RecordingFilter.meetings.includes(meeting, matching: "quarterly"))
            #expect(!RecordingFilter.memos.includes(meeting, matching: "quarterly"))
            #expect(!RecordingFilter.meetings.includes(meeting, matching: "annual"))
        }

        @Test func longestSortMeasuresResidentLegacyAudioWithoutRewritingMetadata() throws {
            let env = try MemoFixture(tmp)
            let legacy = VoiceMemo(createdAt: Date(timeIntervalSince1970: 1))
            let newer = VoiceMemo(createdAt: Date(timeIntervalSince1970: 2))
            _ = try env.record(legacy, frames: 16_000)
            _ = try env.record(newer)
            try env.store.publish(legacy)
            try env.store.publish(newer)
            let metadata = env.folder(legacy).appendingPathComponent("memo.json")
            let original = try JSONEncoder().encode(legacy)
            try original.write(to: metadata)

            let entries = try env.store.catalog().entries.sorted(by: RecordingSort.longest.orders)
            #expect(entries.map(\.id) == [legacy.id, newer.id])
            #expect(entries.first?.memo.duration == 1)
            #expect(try Data(contentsOf: metadata) == original)

            try FileManager.default.removeItem(at: env.folder(legacy).appendingPathComponent("recording.caf"))
            let unavailable = try env.store.catalog().entries.sorted(by: RecordingSort.longest.orders)
            #expect(unavailable.map(\.id) == [newer.id, legacy.id])
            #expect(unavailable.last?.memo.duration == nil)
        }

        @Test func summaryCannotOverwriteACaptureRevisionChangedDuringInference() async throws {
            let env = try MemoFixture(tmp)
            let memo = VoiceMemo()
            _ = try env.record(memo)
            try env.store.publish(memo)
            try env.store.saveTranscript(summaryFixtureText, for: memo.id)
            let transcript = env.folder(memo).appendingPathComponent("transcript.txt")
            let provider = StubSummaryProvider(id: "mock", availability: .available) { _ in
                try Data("Leave the map here.".utf8).write(to: transcript, options: .atomic)
                return summaryFixtureOutput
            }
            await #expect(throws: SummaryError.sourceChanged) {
                try await env.store.generateSummary(
                    for: memo.id, using: SummaryGenerator(providers: [provider]), replacingExisting: true)
            }
            #expect(try env.store.summary(memo.id) == nil)
        }

        @Test func meetingAccessExcludesMemosAndDraftsAndUsesStableIDsAcrossRenameAndDeletion() throws {
            let env = try MemoFixture(tmp)
            let ordinary = VoiceMemo()
            let meeting = VoiceMemo(meetingTitle: "Design review")
            let draft = VoiceMemo(meetingTitle: "Interrupted")
            #expect(try env.store.publishedMeetings().isEmpty)
            for memo in [ordinary, meeting, draft] { _ = try env.record(memo) }
            for memo in [ordinary, meeting] {
                try env.store.publish(memo)
                try env.store.saveTranscript("Words", for: memo.id)
            }
            #expect(try env.store.publishedMeetings().map(\.id) == [meeting.id])
            #expect(try env.store.meetingTranscript(meeting.id) == "Words")
            #expect(throws: MemoError.invalidMemo) { try env.store.meetingTranscript(ordinary.id) }
            #expect(throws: (any Error).self) { try env.store.meetingTranscript(draft.id) }
            #expect(try env.store.meetingNotes(meeting.id).isEmpty)
            try env.store.saveMeetingNotes("Private decision", replacing: "", for: meeting.id)
            #expect(throws: MemoError.notesChanged) {
                try env.store.saveMeetingNotes("Stale", replacing: "", for: meeting.id)
            }
            #expect(try env.store.meetingNotes(meeting.id) == "Private decision")
            #expect(try env.store.meetingTranscript(meeting.id) == "Words")
            #expect(throws: MemoError.longTitle) {
                try env.store.rename(meeting, to: String(repeating: "a", count: 201))
            }
            try env.store.rename(meeting, to: "  Planning  ")
            #expect(try env.store.publishedMeetings().first?.displayTitle == "Planning")
            #expect(throws: MemoError.titleChanged) { try env.store.rename(meeting, to: "Stale") }
            let named = try #require(env.store.publishedMeetings().first)
            try env.store.rename(named, to: "")
            #expect(
                try env.store.publishedMeetings().first?.displayTitle
                    == meeting.createdAt.formatted(date: .abbreviated, time: .shortened))
            #expect(ordinary.displayTitle == ordinary.createdAt.formatted(date: .abbreviated, time: .shortened))
            try env.store.rename(ordinary, to: "Field notes")
            #expect(
                try env.store.catalog().entries.first(where: { $0.id == ordinary.id })?.memo.displayTitle
                    == "Field notes")
            try env.store.delete(MemoEntry(memo: meeting, isDraft: false))
            #expect(try env.store.publishedMeetings().isEmpty)
            #expect(throws: (any Error).self) { try env.store.meetingNotes(meeting.id) }
        }

        @Test func speakerNamesFollowTheRecordingAndSurviveOnlyUnambiguousRechecks() throws {
            let env = try MemoFixture(tmp)
            let memo = VoiceMemo(meetingTitle: "Session")
            _ = try env.record(memo)
            try env.store.publish(memo)
            let one = MeetingTurn(speaker: 1, start: 0, end: 2)
            let two = MeetingTurn(speaker: 2, start: 2, end: 4)
            let original = try env.store.saveSpeakerTurns([one, two], for: memo.id)
            let named = try env.store.renameSpeaker(1, to: "  Léa  ", in: memo.id, replacing: original)
            #expect(try env.store.speakerTurns(memo.id) == named)
            #expect(named.map(\.displayName) == ["Léa", "Speaker 2"])
            #expect(throws: MemoError.invalidSpeakerName) {
                try env.store.renameSpeaker(1, to: "two\nlines", in: memo.id, replacing: named)
            }
            #expect(throws: MemoError.speakersChanged) {
                try env.store.renameSpeaker(1, to: "Stale", in: memo.id, replacing: original)
            }
            #expect(throws: MemoError.speakersChanged) {
                try env.store.saveSpeakerTurns([one], for: memo.id, replacing: original)
            }
            let swapped = [MeetingTurn(speaker: 2, start: 0, end: 2), MeetingTurn(speaker: 1, start: 2, end: 4)]
            let updated = try env.store.saveSpeakerTurns(swapped, for: memo.id, replacing: named)
            #expect(updated.map(\.displayName) == ["Léa", "Speaker 1"])
            let reset = try env.store.renameSpeaker(2, to: " ", in: memo.id, replacing: updated)
            #expect(reset == swapped)
            let restored = try env.store.renameSpeaker(2, to: "Léa", in: memo.id, replacing: reset)
            let merged = [MeetingTurn(speaker: 1, start: 0, end: 4)]
            #expect(try env.store.saveSpeakerTurns(merged, for: memo.id, replacing: restored) == merged)
        }

        @Test func speakerEstimationRequiresALoadedSnapshotAndKeepsUnreadableTurns() throws {
            let env = try MemoFixture(tmp)
            let memo = VoiceMemo(meetingTitle: "Review")
            _ = try env.record(memo)
            try env.store.publish(memo)
            let passage = MemoPassage(start: 0, end: 2, text: "Yes.")
            try env.store.savePassages([passage], for: memo.id)
            let estimate = [MeetingTurn(speaker: 1, start: 0, end: 2)]
            let initial = try env.store.saveSpeakerTurns(estimate, for: memo.id)
            let corrected = try env.store.changeSpeaker(
                at: 0, passage: passage, to: nil, in: memo.id, replacing: initial)
            #expect(throws: MemoError.speakersChanged) {
                try env.store.saveSpeakerTurns(estimate, for: memo.id)
            }
            #expect(try env.store.speakerTurns(memo.id) == corrected)
            #expect(try env.store.saveSpeakerTurns(estimate, for: memo.id, replacing: corrected) == estimate)

            let sidecar = env.folder(memo).appending(path: "speaker-turns.json")
            let corrupt = Data("not JSON".utf8)
            try corrupt.write(to: sidecar)
            #expect(throws: DecodingError.self) { try env.store.speakerTurns(memo.id) }
            #expect(throws: DecodingError.self) { try env.store.saveSpeakerTurns(estimate, for: memo.id) }
            #expect(try Data(contentsOf: sidecar) == corrupt)
        }

        @Test func speakerCorrectionsPersistAndUndoWithoutChangingRecordedContent() throws {
            let env = try MemoFixture(tmp, ownerOnly: true)
            let memo = VoiceMemo(meetingTitle: "Map review")
            _ = try env.record(memo)
            try env.store.publish(memo)
            let folder = env.folder(memo)
            let recording = folder.appending(path: "recording.caf")
            let audio = try Data(contentsOf: recording)
            let passages = [
                MemoPassage(start: 0, end: 2, text: "The map is ready."),
                MemoPassage(start: 2, end: 4, text: "Yes."),
                MemoPassage(start: 4, end: 6, text: "Put it on the table."),
                MemoPassage(start: 6, end: 8, text: "Thanks."),
            ]
            let text = passages.map(\.text).joined(separator: " ")
            try env.store.savePassages(passages, for: memo.id)
            try env.store.saveTranscript(text, for: memo.id)
            let initial = try env.store.saveSpeakerTurns(
                [MeetingTurn(speaker: 1, start: 0, end: 2), MeetingTurn(speaker: 2, start: 2, end: 6)], for: memo.id)
            let named = try env.store.renameSpeaker(
                1, to: "Avery", in: memo.id, replacing: initial, exactSnapshot: true)
            let merged = try env.store.mergeSpeaker(2, into: 1, in: memo.id, replacing: named)
            #expect(try env.store.speakerTurns(memo.id) == merged)
            #expect(
                MeetingTurn.passageSpeakers(for: passages, turns: merged).map { $0?.name } == [
                    "Avery", "Avery", "Avery", nil,
                ])
            #expect(throws: MemoError.speakersChanged) {
                try env.store.restoreSpeakerTurns(named, for: memo.id, replacing: initial)
            }
            #expect(throws: MemoError.speakersChanged) {
                try env.store.changeSpeaker(at: 1, passage: passages[0], to: 1, in: memo.id, replacing: merged)
            }
            let changed = try env.store.changeSpeaker(
                at: 1, passage: passages[1], to: nil, in: memo.id, replacing: merged)
            let corrected = try env.store.renameSpeaker(2, to: "Casey & Jo", in: memo.id, replacing: changed)
            let reopened = try #require(try env.store.speakerTurns(memo.id))
            #expect(reopened == corrected)
            let labels = MeetingTurn.passageSpeakers(for: passages, turns: reopened)
            #expect(labels.map { $0?.name } == ["Avery", "Casey & Jo", "Avery", nil])
            #expect(labels.map { $0?.isCorrection } == [false, true, false, nil])
            #expect(
                try env.store.attributedTranscript(memo.id, original: text, turns: reopened)
                    == "Avery (estimate): The map is ready.\nCasey & Jo: Yes.\nAvery (estimate): Put it on the table.\nThanks."
            )
            #expect(
                try env.store.attributedTranscript(memo.id, original: "Other text", turns: []) == "Other text")
            #expect(try CaptionExport.render(passages, as: .srt, speakerTurns: reopened).contains("Casey & Jo: Yes."))
            #expect(
                try CaptionExport.render(passages, as: .vtt, speakerTurns: reopened).contains("Casey &amp; Jo: Yes."))

            try env.store.restoreSpeakerTurns(changed, for: memo.id, replacing: corrected)
            try env.store.restoreSpeakerTurns(merged, for: memo.id, replacing: changed)
            try env.store.restoreSpeakerTurns(named, for: memo.id, replacing: merged)
            try env.store.restoreSpeakerTurns(initial, for: memo.id, replacing: named)
            #expect(try env.store.speakerTurns(memo.id) == initial)
            try env.store.restoreSpeakerTurns(named, for: memo.id, replacing: initial)
            let reassigned = try env.store.changeSpeaker(
                at: 3, passage: passages[3], to: 1, in: memo.id, replacing: named)
            #expect(
                MeetingTurn.passageSpeakers(for: passages, turns: reassigned).map { $0?.name } == [
                    "Avery", "Speaker 2", "Speaker 2", "Avery",
                ])
            #expect(try env.store.transcript(memo.id) == text)
            #expect(try env.store.passages(memo.id) == passages)
            #expect(try Data(contentsOf: recording) == audio)
            let attributes = try FileManager.default.attributesOfItem(
                atPath: folder.appending(path: "speaker-turns.json").path)
            #expect(attributes[.posixPermissions] as? Int == 0o600)
        }

        @Test func attributedTranscriptUsesGeneratedTimedDialogueWithoutReplacingOriginal() throws {
            let env = try MemoFixture(tmp)
            let memo = VoiceMemo(meetingTitle: "Review")
            _ = try env.record(memo)
            try env.store.publish(memo)
            let original = "Yes, the map is ready."
            try env.store.saveTranscript(original, for: memo.id)
            let initial = try env.store.saveSpeakerTurns([MeetingTurn(speaker: 1, start: 0, end: 2)], for: memo.id)
            #expect(try env.store.attributedTranscript(memo.id, original: original, turns: initial) == original)

            let passages = [MemoPassage(start: 0, end: 2, text: "Yes. The map is ready.")]
            try env.store.saveTranscript(passages[0].text, for: memo.id)
            try env.store.savePassages(passages, for: memo.id)
            let corrected = try env.store.changeSpeaker(
                at: 0, passage: passages[0], to: nil, in: memo.id, replacing: initial)
            let named = try env.store.renameSpeaker(2, to: "Avery", in: memo.id, replacing: corrected)
            #expect(try env.store.transcript(memo.id) == original)
            #expect(
                try env.store.attributedTranscript(memo.id, original: original, turns: named)
                    == "Avery: Yes. The map is ready.")
        }

        @Test func timedPassagesSurviveReloadAndSpeakerEstimatesRequireOneDominantVoice() async throws {
            let env = try MemoFixture(tmp)
            let memo = VoiceMemo(meetingTitle: "Session")
            _ = try env.record(memo)
            try env.store.publish(memo)
            let pipeline = MemoTranscription(transcriber: MemoTestTranscriber(), windowSeconds: 0.05)
            let cues = try await pipeline.passages(entry: MemoEntry(memo: memo, isDraft: false), store: env.store)
            #expect(cues.count > 1)
            for cue in cues {
                #expect(cue.contains(cue.start))
                #expect(!cue.contains(cue.end))
                #expect(cue.end > cue.start && cue.end <= 3450.0 / 16000)
            }
            #expect(try env.store.passages(memo.id) == nil)
            try env.store.savePassages(cues, for: memo.id)
            try env.store.savePassages([], for: memo.id)
            #expect(try env.store.passages(memo.id) == cues)
            #expect(try env.store.speakerTurns(memo.id) == nil)
            let turns = [MeetingTurn(speaker: 1, start: 0, end: 3), MeetingTurn(speaker: 2, start: 2, end: 5)]
            try env.store.saveSpeakerTurns(turns, for: memo.id)
            #expect(try env.store.speakerTurns(memo.id) == turns)
            let plain = VoiceMemo()
            _ = try env.record(plain)
            try env.store.publish(plain)
            try env.store.saveSpeakerTurns([turns[0]], for: plain.id)
            #expect(try env.store.catalog().entries.first { $0.id == plain.id }?.memo.meetingOrigin == nil)
            try env.store.saveSpeakerTurns(turns, for: plain.id, replacing: [turns[0]])
            #expect(try env.store.catalog().entries.first { $0.id == plain.id }?.memo.meetingOrigin == .detected)
            #expect(try !env.store.publishedMeetings().contains { $0.id == plain.id })
            #expect(throws: MemoError.invalidMemo) { try env.store.meetingTranscript(plain.id) }
            try env.store.setAssistantSharing(true, for: plain.id)
            #expect(try env.store.publishedMeetings().contains { $0.id == plain.id })
            try env.store.setAssistantSharing(false, for: plain.id)
            #expect(try !env.store.publishedMeetings().contains { $0.id == plain.id })
            try env.store.classifyAsMeeting(false, for: plain.id)
            try env.store.saveSpeakerTurns(turns, for: plain.id, replacing: turns)
            #expect(try env.store.catalog().entries.first { $0.id == plain.id }?.memo.meetingOrigin == nil)
            #expect(throws: MemoError.invalidMemo) { try env.store.setAssistantSharing(true, for: plain.id) }
            try env.store.classifyAsMeeting(true, for: plain.id)
            #expect(try env.store.catalog().entries.first { $0.id == plain.id }?.memo.meetingOrigin == .selected)
            #expect(try !env.store.publishedMeetings().contains { $0.id == plain.id })
            let phrases = [(0.0, 2.0), (2, 3), (3, 5), (6, 7)].map { MemoPassage(start: $0.0, end: $0.1, text: "test") }
            #expect(MeetingTurn.labels(for: phrases, turns: turns) == [1, nil, 2, nil])
        }

        @Test func readableTimingsPermitCaptionExportWhenTranscriptIsUnreadable() throws {
            let env = try MemoFixture(tmp, ownerOnly: true)
            let memo = VoiceMemo(screenRecording: true)
            let movie = try env.store.begin(memo)
            try Data("invented movie bytes".utf8).write(to: movie)
            try env.store.protectScreenRecordingDraft(memo)
            try env.store.publish(memo)
            try Data([0xFF]).write(to: env.folder(memo).appendingPathComponent("transcript.txt"))
            try env.store.savePassages([MemoPassage(start: 0, end: 1, text: "The demo begins now.")], for: memo.id)

            let transcript = Result { try env.store.transcript(memo.id) }
            #expect(throws: (any Error).self) { try transcript.get() }
            let passages = try #require(try env.store.passages(memo.id))
            #expect(try CaptionExport.unavailable(transcript: transcript.get(), passages: passages) == nil)
            let entry = try #require(env.store.catalog().entries.first)
            #expect(entry.captionExportUnavailable == nil)
            #expect(entry.captionedVideoUnavailable == nil)
        }

        @Test func timingRecoveryReplacesAnEmptySidecarButKeepsExistingPassages() throws {
            let env = try MemoFixture(tmp)
            let memo = VoiceMemo()
            _ = try env.record(memo)
            try env.store.publish(memo)
            let original = "The blue notebook is ready."
            try env.store.saveTranscript(original, for: memo.id)
            try env.store.savePassages([], for: memo.id)
            #expect(try env.store.catalog().entries.first?.captionExportUnavailable == .needsTimings)
            let cues = [MemoPassage(start: 0, end: 0.1, text: original)]
            try env.store.savePassages(cues, for: memo.id, replacingEmpty: true)
            try env.store.savePassages([], for: memo.id, replacingEmpty: true)
            #expect(try env.store.passages(memo.id) == cues)
            #expect(try env.store.transcript(memo.id) == original)
            #expect(try env.store.catalog().entries.first?.captionExportUnavailable == nil)
        }

        @Test func importCopiesAnAudioFileAndRejectsUnreadableInput() throws {
            let env = try MemoFixture(tmp)
            let original = try env.record(VoiceMemo())
            let imported = VoiceMemo(meetingTitle: "Call")
            let destination = try env.store.begin(imported)
            let bytes = try Data(contentsOf: original)
            try MeetingAudioImport.copy(from: original, to: destination)
            try env.store.publish(imported)
            let entry = try #require(env.store.publishedMeetings().first)
            #expect(
                try env.store.readAudio(MemoEntry(memo: entry, isDraft: false)) {
                    try AVAudioFile(forReading: $0).length
                } == 3450)
            #expect(try Data(contentsOf: original) == bytes)
            #expect(throws: MemoError.invalidAudio) {
                try MeetingAudioImport.copy(from: tmp.directory, to: destination)
            }
        }

        @Test func standaloneImportRequiresOptInForAssistantAccess() throws {
            let env = try MemoFixture(tmp)
            let original = try env.record(VoiceMemo())
            let imported = VoiceMemo(meetingTitle: "Private import", sharingOverride: false)
            let destination = try env.store.begin(imported)
            try MeetingAudioImport.copy(from: original, to: destination)
            try env.store.publish(imported)
            try env.store.saveTranscript("A fixture transcript.", for: imported.id)

            let saved = try #require(env.store.catalog().entries.first { $0.id == imported.id }?.memo)
            #expect(saved.meetingOrigin == .recorded)
            #expect(!saved.sharedWithAuthorizedAssistants)
            #expect(try env.store.publishedMeetings().isEmpty)
            #expect(throws: MemoError.invalidMemo) { try env.store.meetingTranscript(imported.id) }

            try env.store.setAssistantSharing(true, for: imported.id)
            #expect(try env.store.publishedMeetings().map(\.id) == [imported.id])
            #expect(try env.store.meetingTranscript(imported.id) == "A fixture transcript.")
        }

        @Test func browsingReadsDurationWithoutOpeningRecordingAndAcceptsOlderManifests() throws {
            let env = try MemoFixture(tmp)
            let memo = VoiceMemo()
            _ = try env.record(memo, frames: 8_000)
            try env.store.publish(memo)
            let directory = env.folder(memo)
            // Model an evicted document: the audio is unavailable while the small manifest remains.
            try FileManager.default.removeItem(at: directory.appendingPathComponent("recording.caf"))
            #expect(try env.store.catalog().entries.first?.memo.duration == 0.5)
            try JSONEncoder().encode(memo).write(to: directory.appendingPathComponent("memo.json"))
            let old = try #require(env.store.catalog().entries.first)
            #expect(old.id == memo.id)
            #expect(old.memo.duration == nil)
        }

        @Test func savesAudioBeforeTranscriptionAndRestoresOnRelaunch() throws {
            let env = try MemoFixture(tmp)
            let memo = VoiceMemo()
            let draft = try env.record(memo)
            let bytes = try Data(contentsOf: draft)
            #expect(try env.store.catalog().entries == [MemoEntry(memo: memo, isDraft: true)])
            try env.store.publish(memo)
            #expect(!FileManager.default.fileExists(atPath: draft.path))

            let reopened = try MemoStore(library: env.library, drafts: env.drafts)
            let entry = try #require(reopened.catalog().entries.first)
            #expect(!entry.isDraft)
            #expect(try reopened.readAudio(entry) { try Data(contentsOf: $0) } == bytes)
            #expect(try reopened.transcript(memo.id) == nil)
            try reopened.saveTranscript("Check the blue envelope.", for: memo.id)
            #expect(try reopened.transcript(memo.id) == "Check the blue envelope.")
            #expect(try reopened.catalog().entries.first?.preview == "Check the blue envelope.")
            try reopened.saveTranscript("An old retry", for: memo.id)
            #expect(try reopened.transcript(memo.id) == "Check the blue envelope.")
            try reopened.delete(entry)
            #expect(try reopened.catalog().entries.isEmpty)
            #expect(throws: (any Error).self) { try reopened.saveTranscript("Late completion", for: memo.id) }
        }

        @Test func searchesTitlesAndDownloadedTranscriptAndNoteExcerpts() throws {
            let env = try MemoFixture(tmp)
            let memo = VoiceMemo(meetingTitle: "Design Review")
            _ = try env.record(memo)
            try env.store.publish(memo)
            try env.store.saveTranscript("Open the prototype and take a look.", for: memo.id)
            try env.store.saveMeetingNotes(
                "Next step: send the café menu.\nTry it on Thursday.", replacing: "", for: memo.id)

            let entry = try #require(env.store.catalog().entries.first)
            #expect(entry.matchesSearch("review  PROTOTYPE Cafe"))
            #expect(entry.matchesSearch("Thursday"))
            #expect(entry.matchesSearch("  "))
            #expect(!entry.matchesSearch("review budget"))
        }

        @Test func catalogPreviewRequiresResidentFileContents() throws {
            #expect(MemoStore.canPreview(ubiquitous: false, status: nil))
            #expect(MemoStore.canPreview(ubiquitous: true, status: .current))
            #expect(!MemoStore.canPreview(ubiquitous: true, status: nil))
            #expect(!MemoStore.canPreview(ubiquitous: true, status: .notDownloaded))
            #expect(!MemoStore.canPreview(ubiquitous: true, status: .downloaded))
            #expect(MemoStore.hasLocalContents(flags: 0))
            #expect(!MemoStore.hasLocalContents(flags: UInt32(SF_DATALESS)))

            let env = try MemoFixture(tmp)
            let memo = VoiceMemo(meetingTitle: "Design Review")
            _ = try env.record(memo)
            try env.store.publish(memo)
            let outsideNotes = tmp.directory.appendingPathComponent("outside-notes.txt")
            try Data("Do not index this".utf8).write(to: outsideNotes)
            try FileManager.default.createSymbolicLink(
                at: env.folder(memo).appendingPathComponent("notes.txt"), withDestinationURL: outsideNotes)
            #expect(try env.store.catalog().entries.first?.notesPreview == nil)
        }

        @Test func retryAfterInterruptedPublishFinishesIdenticalCopyAndRetainsConflictingOriginal() throws {
            let env = try MemoFixture(tmp)
            let memo = VoiceMemo()
            let draft = try env.record(memo)
            try FileManager.default.copyItem(at: draft.deletingLastPathComponent(), to: env.folder(memo))
            let publishedFile = env.folder(memo).appendingPathComponent("recording.caf")
            try Data("different recording".utf8).write(to: publishedFile)
            #expect(throws: MemoError.conflict) { try env.store.publish(memo) }
            #expect(FileManager.default.fileExists(atPath: draft.path))
            #expect(try env.store.catalog().entries.first?.isDraft == true)
            try Data(contentsOf: draft).write(to: publishedFile)
            try env.store.publish(memo)
            #expect(!FileManager.default.fileExists(atPath: draft.path))
            #expect(try env.store.catalog().entries.first?.isDraft == false)
        }

        @Test func librarySwitchKeepsUnpublishedDraftAtOriginalDestination() throws {
            let env = try MemoFixture(tmp)
            let memo = VoiceMemo()
            _ = try env.record(memo)
            let alternate = tmp.directory.appendingPathComponent("Alternate")
            try FileManager.default.createDirectory(at: alternate, withIntermediateDirectories: false)
            _ = try LibraryFolderStore.initializeIdentity(at: alternate)
            let second = try MemoStore(library: alternate, drafts: env.drafts)
            #expect(try second.catalog().entries.isEmpty)
            let original = try #require(env.store.catalog().entries.first)
            try env.store.delete(original)
            #expect(try env.store.catalog().entries.isEmpty)
        }

        @Test func renameFindsRecoverableDraftAndReplacedLibraryCannotReceiveIt() throws {
            let env = try MemoFixture(tmp)
            let memo = VoiceMemo()
            _ = try env.record(memo)
            let moved = tmp.directory.appendingPathComponent("Renamed")
            try FileManager.default.moveItem(at: env.library, to: moved)
            try FileManager.default.createDirectory(at: env.library, withIntermediateDirectories: false)
            _ = try LibraryFolderStore.initializeIdentity(at: env.library)
            #expect(throws: LibraryFolderError.changedLibrary) { try env.store.publish(memo) }
            let reopened = try MemoStore(library: moved, drafts: env.drafts)
            #expect(try reopened.catalog().entries.first?.id == memo.id)
            try reopened.publish(memo)
            #expect(try reopened.catalog().entries.first?.isDraft == false)
        }

        @Test func missingLibraryDoesNotRecreateItOrLoseDraft() throws {
            let env = try MemoFixture(tmp)
            let memo = VoiceMemo()
            let draft = try env.record(memo)
            try FileManager.default.removeItem(at: env.library)
            #expect(throws: (any Error).self) { try env.store.publish(memo) }
            #expect(FileManager.default.fileExists(atPath: draft.path))
            #expect(!FileManager.default.fileExists(atPath: env.library.path))
        }

        @Test func malformedItemDoesNotHideOtherItemsOrFollowLinkedAudio() throws {
            let env = try MemoFixture(tmp)
            let memo = VoiceMemo()
            _ = try env.record(memo)
            try env.store.publish(memo)
            let bad = env.folder(VoiceMemo())
            try FileManager.default.createDirectory(at: bad, withIntermediateDirectories: false)
            try Data("broken".utf8).write(to: bad.appendingPathComponent("memo.json"))
            let catalog = try env.store.catalog()
            #expect(catalog.warnings.count == 1)
            let entry = try #require(catalog.entries.first)
            #expect(entry.id == memo.id)
            let audio = env.folder(memo).appendingPathComponent("recording.caf")
            try FileManager.default.removeItem(at: audio)
            try FileManager.default.createSymbolicLink(
                at: audio, withDestinationURL: bad.appendingPathComponent("memo.json"))
            #expect(throws: MemoError.invalidMemo) { _ = try env.store.readAudio(entry) { try Data(contentsOf: $0) } }
        }

        @Test func emptyTranscriptStaysCompleteAcrossReloads() throws {
            let env = try MemoFixture(tmp)
            let memo = VoiceMemo()
            _ = try env.record(memo)
            try env.store.publish(memo)
            try env.store.saveTranscript("", for: memo.id)
            #expect(try env.store.transcript(memo.id) == "")
            #expect(try env.store.catalog().entries.first?.preview == nil)
        }

        @Test func newestFirstAndUnstartedRecordingCanBeDiscarded() throws {
            let env = try MemoFixture(tmp)
            let first = VoiceMemo(createdAt: .distantPast)
            let last = VoiceMemo(createdAt: .now)
            _ = try env.record(first)
            _ = try env.store.begin(last)
            #expect(try env.store.catalog().entries.map(\.id) == [last.id, first.id])
            try env.store.discardUnstarted(last)
            #expect(try env.store.catalog().entries.map(\.id) == [first.id])
        }

        @Test func transcriptionReadsEveryFrameExactlyOnceAcrossWindowBoundaries() async throws {
            let env = try MemoFixture(tmp)
            let memo = VoiceMemo()
            let frames = 3_450
            _ = try env.record(memo, frames: frames)
            try env.store.publish(memo)
            let entry = try #require(env.store.catalog().entries.first)
            let reader = MemoTestTranscriber()
            let pipeline = MemoTranscription(transcriber: reader, windowSeconds: 0.05)
            let text = try await pipeline.run(entry: entry, store: env.store)
            let chunks = await reader.chunks
            #expect(chunks.allSatisfy { $0.count <= 800 })
            #expect(chunks.count > 1)
            #expect(chunks.flatMap { $0 } == (0..<frames).map { Float($0) / Float(frames) })
            #expect(text == (1...chunks.count).map(String.init).joined(separator: " "))
        }

        @Test func quietMicrophoneDraftLevelsReachPlaybackAndTranscription() async throws {
            let env = try MemoFixture(tmp)
            let memo = VoiceMemo()
            let draft = try env.store.begin(memo)
            let rate = 16_000
            let samples = studioTone(hz: 431, peak: 0.004, frames: rate * 2, rate: rate)
            do {
                let format = try #require(AVAudioFormat(standardFormatWithSampleRate: Double(rate), channels: 1))
                var settings = format.settings
                settings[AVLinearPCMIsFloatKey] = false
                settings[AVLinearPCMBitDepthKey] = 16
                let writer = try AVAudioFile(forWriting: draft, settings: settings)
                let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: UInt32(samples.count)))
                buffer.frameLength = buffer.frameCapacity
                let destination = try #require(buffer.floatChannelData?[0])
                for (index, sample) in samples.enumerated() { destination[index] = sample }
                try writer.write(from: buffer)
            }
            let before = try PCMBuffer.load(contentsOf: draft)
            let beforeFormat = try AVAudioFile(forReading: draft).fileFormat
            try StudioMicrophonePreparation.prepareDraft(at: draft)
            try env.store.publish(memo)
            let entry = try #require(env.store.catalog().entries.first)
            let playback = try env.store.readAudio(entry) { url in
                let file = try AVAudioFile(forReading: url)
                #expect(file.fileFormat == beforeFormat)
                let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 16_384))
                var samples: [Float] = []
                while file.framePosition < file.length {
                    try file.read(into: buffer)
                    try #require(buffer.frameLength > 0)
                    samples += PCMBuffer.monoSamples(buffer)
                }
                return PipelinePayload(samples: samples, sampleRate: file.processingFormat.sampleRate)
            }
            let reader = MemoTestTranscriber()
            _ = try await MemoTranscription(transcriber: reader).run(entry: entry, store: env.store)
            let transcribed = await reader.chunks.flatMap { $0 }
            #expect(transcribed.elementsEqual(playback.samples))
            #expect(playback.sampleRate == before.sampleRate)
            #expect(playback.samples.count == before.samples.count)
            let raw = AudioLevel(samples: before.samples.suffix(rate))
            let leveled = AudioLevel(samples: playback.samples.suffix(rate))
            #expect(leveled.rmsDecibels > raw.rmsDecibels + 20)
            print(
                String(
                    format:
                        "Studio levels (saved microphone CAF): %.2f RMS / %.2f peak dBFS -> %.2f RMS / %.2f peak dBFS",
                    raw.rmsDecibels, raw.peakDecibels, leveled.rmsDecibels, leveled.peakDecibels))
        }

        @Test func invalidMicrophoneDraftIsNotReplaced() throws {
            let env = try MemoFixture(tmp)
            let draft = try env.store.begin(VoiceMemo())
            let original = Data("Not PCM".utf8)
            try original.write(to: draft)
            #expect(throws: (any Error).self) { try StudioMicrophonePreparation.prepareDraft(at: draft) }
            #expect(try Data(contentsOf: draft) == original)
        }

        @Test func failedMicrophoneDraftCommitKeepsPlayableOriginal() throws {
            let env = try MemoFixture(tmp)
            let memo = VoiceMemo()
            let draft = try env.record(memo)
            let original = try Data(contentsOf: draft)
            var staged: URL?
            #expect(throws: POSIXError(.EACCES)) {
                try StudioMicrophonePreparation.prepareDraft(at: draft) { temporary, destination in
                    staged = temporary
                    #expect(destination == draft)
                    #expect(temporary.deletingLastPathComponent() == draft.deletingLastPathComponent())
                    let processed = try PCMBuffer.load(contentsOf: temporary)
                    #expect(processed.samples.count == 3_450)
                    #expect(try Data(contentsOf: destination) == original)
                    throw POSIXError(.EACCES)
                }
            }
            #expect(try Data(contentsOf: draft) == original)
            #expect(!FileManager.default.fileExists(atPath: try #require(staged).path))
            try env.store.publish(memo)
            let entry = try #require(env.store.catalog().entries.first)
            #expect(try env.store.readAudio(entry) { try AVAudioFile(forReading: $0).length } == 3_450)
        }

        @Test func transcriptionFailureLeavesAudioPlayableAndTranscriptPending() async throws {
            let env = try MemoFixture(tmp)
            let memo = VoiceMemo()
            _ = try env.record(memo)
            try env.store.publish(memo)
            let entry = try #require(env.store.catalog().entries.first)
            let pipeline = MemoTranscription(transcriber: MemoTestTranscriber(fail: true))
            await #expect(throws: MemoError.invalidAudio) { try await pipeline.run(entry: entry, store: env.store) }
            #expect(try env.store.transcript(memo.id) == nil)
            let frames = try env.store.readAudio(entry) { try AVAudioFile(forReading: $0).length }
            #expect(frames == 3_450)
            let text = try await MemoTranscription(transcriber: MemoTestTranscriber()).run(
                entry: entry, store: env.store)
            try env.store.saveTranscript(text, for: entry.id)
            #expect(try env.store.transcript(entry.id) == "1")
        }
    }

    private actor MemoTestTranscriber: DictationTranscribing {
        let fail: Bool
        var chunks: [[Float]] = []

        init(fail: Bool = false) { self.fail = fail }

        func transcribe(_ recording: PipelinePayload) async throws -> String {
            if fail { throw MemoError.invalidAudio }
            chunks.append(recording.samples)
            return String(chunks.count)
        }
    }
#endif
