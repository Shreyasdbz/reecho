// Exercises draft recovery, independent audio/transcript persistence, and bounded transcription with real PCM files.

#if os(macOS)
    import AVFoundation
    import Foundation
    import Testing

    @testable import ReechoCore

    private struct MemoFixture {
        let library: URL
        let drafts: URL
        let store: MemoStore

        init(_ temporary: TemporaryDatabase) throws {
            library = temporary.directory.appendingPathComponent("Library")
            drafts = temporary.directory.appendingPathComponent("Drafts")
            try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
            _ = try LibraryFolderStore.initializeIdentity(at: library)
            store = try MemoStore(library: library, drafts: drafts)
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
