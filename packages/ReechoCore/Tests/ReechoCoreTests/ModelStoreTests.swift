// ModelStoreTests.swift
// Model installation against an in-memory transport: verification, resuming,
// retrying and the error states. No network is used.

import Foundation
import Testing

@testable import ReechoCore

/// Serves file contents from memory and can be told to fail, truncate or corrupt a number of fetches.
final class FakeTransport: ModelTransport, @unchecked Sendable {
    enum Fault {
        /// Throws before writing anything.
        case fail
        /// Writes only this many bytes, then throws.
        case dropAfter(Int)
        /// Writes this content instead of the real one.
        case substitute(Data)
        /// Suspends until the task is cancelled.
        case hang
    }

    struct Offline: Error, LocalizedError {
        var errorDescription: String? { "offline" }
    }

    private let lock = NSLock()
    private var contents: [URL: Data] = [:]
    private var faults: [Fault] = []
    private var offsets: [Int64] = []

    func serve(_ data: Data, at url: URL) { lock.withLock { contents[url] = data } }
    func inject(_ fault: Fault...) { lock.withLock { faults += fault } }
    /// The resume offsets of the fetches so far.
    var requestedOffsets: [Int64] { lock.withLock { offsets } }

    func fetch(
        _ url: URL, resumingAt offset: Int64, into destination: URL, limit: Int64,
        onBytes: @escaping @Sendable (Int64) -> Void
    ) async throws {
        let (data, fault) = lock.withLock { () -> (Data, Fault?) in
            offsets.append(offset)
            return (contents[url] ?? Data(), faults.isEmpty ? nil : faults.removeFirst())
        }
        var body = data.dropFirst(Int(offset))
        switch fault {
        case .fail: throw Offline()
        case .hang:
            try await Task.sleep(for: .seconds(60))
        case .dropAfter(let count): body = body.prefix(count)
        case .substitute(let other): body = other.dropFirst(Int(offset))
        case nil: break
        }
        var existing = (try? Data(contentsOf: destination)) ?? Data()
        existing.append(body)
        try existing.write(to: destination)
        onBytes(Int64(existing.count))
        if case .dropAfter = fault { throw Offline() }
    }
}

private final class ProgressLog: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [ModelInstallProgress] = []
    func add(_ progress: ModelInstallProgress) { lock.withLock { entries.append(progress) } }
    var all: [ModelInstallProgress] { lock.withLock { entries } }
}

@Suite struct ModelStoreTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(
        "reecho-store-\(UUID().uuidString)", isDirectory: true)
    private let transport = FakeTransport()
    private let small = Data("vocabulary".utf8)
    private let large = Data((0..<4_096).map { UInt8(truncatingIfNeeded: $0 &* 7) })

    private func sha(_ data: Data) -> String {
        var digest = PortableSHA256()
        digest.update(data)
        return digest.finalizeHex()
    }

    private func file(_ path: String, _ data: Data, sha256: String? = nil) throws -> ModelFile {
        let url = try #require(URL(string: "https://models.test/\(path)"))
        transport.serve(data, at: url)
        return ModelFile(path: path, url: url, sha256: sha256 ?? sha(data), byteCount: Int64(data.count))
    }

    private func manifest() throws -> ModelManifest {
        ModelManifest(
            id: "test-model",
            files: [try file("vocab.json", small), try file("Encoder.mlmodelc/weights/weight.bin", large)])
    }

    private func store(attempts: Int = 3) -> ModelStore {
        ModelStore(directory: root, transport: transport, maximumAttempts: attempts) { _ in }
    }

    private func cleanUp() { try? FileManager.default.removeItem(at: root) }

    @Test func installsAndVerifiesEveryFile() async throws {
        defer { cleanUp() }
        let manifest = try manifest()
        let log = ProgressLog()
        #expect(!store().hasFiles(of: manifest))
        let directory = try await store().install(manifest) { log.add($0) }
        #expect(directory == root.appendingPathComponent("test-model", isDirectory: true))
        #expect(try Data(contentsOf: directory.appendingPathComponent("vocab.json")) == small)
        #expect(try Data(contentsOf: directory.appendingPathComponent("Encoder.mlmodelc/weights/weight.bin")) == large)
        #expect(store().hasFiles(of: manifest))
        #expect(manifest.totalByteCount == Int64(small.count + large.count))

        let progress = log.all
        #expect(progress.first?.fraction == 0)
        #expect(progress.last?.fraction == 1)
        #expect(progress.contains { $0.phase == .downloading })
        #expect(progress.map(\.completedByteCount) == progress.map(\.completedByteCount).sorted())
        // Nothing is left behind in the partial directory.
        let partial = directory.appendingPathComponent(".partial/vocab.json")
        #expect(!FileManager.default.fileExists(atPath: partial.path))
    }

    @Test func secondInstallVerifiesWithoutDownloading() async throws {
        defer { cleanUp() }
        let manifest = try manifest()
        try await store().install(manifest)
        let fetches = transport.requestedOffsets.count
        let log = ProgressLog()
        try await store().install(manifest) { log.add($0) }
        #expect(transport.requestedOffsets.count == fetches)
        #expect(log.all.allSatisfy { $0.phase == .verifying })
    }

    @Test func damagedFileOnDiskIsReplaced() async throws {
        defer { cleanUp() }
        let manifest = try manifest()
        let directory = try await store().install(manifest)
        let weights = directory.appendingPathComponent("Encoder.mlmodelc/weights/weight.bin")
        var damaged = large
        damaged[100] ^= 0xFF
        try damaged.write(to: weights)
        #expect(store().hasFiles(of: manifest))
        try await store().install(manifest)
        #expect(try Data(contentsOf: weights) == large)
    }

    @Test func interruptedDownloadResumesFromTheBytesOnDisk() async throws {
        defer { cleanUp() }
        let manifest = try manifest()
        transport.inject(.dropAfter(1_000))
        let single = ModelManifest(id: manifest.id, files: [manifest.files[1]])
        let directory = try await store().install(single)
        #expect(transport.requestedOffsets == [0, 1_000])
        #expect(try Data(contentsOf: directory.appendingPathComponent(single.files[0].path)) == large)
    }

    @Test func partialFileSurvivesAFailedInstallAndIsResumedLater() async throws {
        defer { cleanUp() }
        let single = ModelManifest(id: "test-model", files: [try manifest().files[1]])
        transport.inject(.dropAfter(1_500), .fail)
        await #expect(throws: ModelStoreError.downloadFailed(file: single.files[0].path, reason: "offline")) {
            try await store(attempts: 2).install(single)
        }
        #expect(!store().hasFiles(of: single))
        try await store().install(single)
        #expect(transport.requestedOffsets == [0, 1_500, 1_500])
        #expect(store().hasFiles(of: single))
    }

    @Test func retriesWithTheConfiguredDelays() async throws {
        defer { cleanUp() }
        let single = ModelManifest(id: "test-model", files: [try manifest().files[0]])
        let retries = ProgressCounter()
        transport.inject(.fail, .fail)
        let store = ModelStore(directory: root, transport: transport, maximumAttempts: 3) { retries.add($0) }
        try await store.install(single)
        #expect(retries.values == [1, 2])
    }

    @Test func checksumMismatchIsRetriedThenReported() async throws {
        defer { cleanUp() }
        let single = ModelManifest(id: "test-model", files: [try manifest().files[1]])
        var corrupt = large
        corrupt[0] ^= 0x01

        // One corrupt response: the bad file is discarded and the next attempt starts from zero.
        transport.inject(.substitute(corrupt))
        try await store().install(single)
        #expect(transport.requestedOffsets == [0, 0])

        try store().remove(single)
        transport.inject(.substitute(corrupt), .substitute(corrupt))
        let error = await #expect(throws: ModelStoreError.self) { try await store(attempts: 2).install(single) }
        #expect(
            error == .checksumMismatch(file: single.files[0].path, expected: sha(large), actual: sha(corrupt)))
        // Neither the final file nor the corrupt partial is left on disk.
        let directory = store().directory(for: single)
        #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent(single.files[0].path).path))
        #expect(
            !FileManager.default.fileExists(
                atPath: directory.appendingPathComponent(".partial").appendingPathComponent(single.files[0].path).path))
    }

    @Test func shortResponseIsReportedWithByteCounts() async throws {
        defer { cleanUp() }
        let url = try #require(URL(string: "https://models.test/short.bin"))
        transport.serve(Data("abc".utf8), at: url)
        let single = ModelManifest(
            id: "test-model", files: [ModelFile(path: "short.bin", url: url, sha256: "00", byteCount: 10)])
        await #expect(throws: ModelStoreError.downloadFailed(file: "short.bin", reason: "received 3 of 10 bytes")) {
            try await store(attempts: 1).install(single)
        }
    }

    @Test func oversizedPartialFileIsStartedOver() async throws {
        defer { cleanUp() }
        let single = ModelManifest(id: "test-model", files: [try manifest().files[0]])
        let partial = store().directory(for: single).appendingPathComponent(".partial/vocab.json")
        try FileManager.default.createDirectory(
            at: partial.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 1, count: small.count + 5).write(to: partial)
        try await store().install(single)
        #expect(transport.requestedOffsets == [0])
    }

    @Test func cancellationStopsTheInstall() async throws {
        defer { cleanUp() }
        let manifest = try manifest()
        transport.inject(.hang)
        let store = store()
        let task = Task { try await store.install(manifest) }
        try await Task.sleep(for: .milliseconds(50))
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test func removeDeletesTheModelAndToleratesAbsence() async throws {
        defer { cleanUp() }
        let manifest = try manifest()
        try store().remove(manifest)
        try await store().install(manifest)
        try store().remove(manifest)
        #expect(!store().hasFiles(of: manifest))
    }

    @Test func attemptsAreAtLeastOne() {
        #expect(ModelStore(directory: root, transport: transport, maximumAttempts: 0).maximumAttempts == 1)
    }

    @Test func defaultDirectoryIsInApplicationSupport() {
        let path = ModelStore.defaultDirectory.path
        #expect(path.hasSuffix("/Reecho/Models"))
        #expect(path.contains("Application Support") || path.contains(".local/share") || path.contains("tmp"))
    }

    @Test func defaultBackoffWaitsBeforeRetrying() async throws {
        let start = ContinuousClock.now
        let task = Task { try await ModelStore.exponentialBackoff(6) }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(start.duration(to: .now) < .seconds(5))
    }

    @Test func progressFractionHandlesAnEmptyModel() {
        #expect(ModelInstallProgress(phase: .verifying, completedByteCount: 0, totalByteCount: 0).fraction == 1)
        #expect(ModelInstallProgress(phase: .downloading, completedByteCount: 5, totalByteCount: 10).fraction == 0.5)
    }

    @Test func errorsHaveDisplayText() {
        let download = ModelStoreError.downloadFailed(file: "a.bin", reason: "offline")
        let checksum = ModelStoreError.checksumMismatch(file: "a.bin", expected: "1", actual: "2")
        #expect(download.message.contains("a.bin: offline"))
        #expect(checksum.message.contains("failed verification"))
    }
}

private final class ProgressCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var retries: [Int] = []
    func add(_ retry: Int) { lock.withLock { retries.append(retry) } }
    var values: [Int] { lock.withLock { retries } }
}
