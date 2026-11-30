// ModelStore.swift
// Keeps model files on disk outside the app bundle. A model is downloaded on
// first use and every file is checked against the manifest's SHA-256 each
// time before the model is handed to an engine. Interrupted downloads resume
// from the bytes already on disk, and failures are retried a bounded number
// of times before a clear error is reported.

import Foundation

/// Fetches the bytes of a model file. The only part of model installation that touches the network.
public protocol ModelTransport: Sendable {
    /// Appends the content of `url`, starting at byte `offset`, to the file at `destination`.
    ///
    /// When the server cannot resume, the implementation starts `destination` over from the first byte.
    /// - Parameter limit: The size `destination` must not exceed; the implementation stops with an error
    ///   rather than write more.
    /// - Parameter onBytes: Called with the size of `destination` as it grows.
    func fetch(
        _ url: URL, resumingAt offset: Int64, into destination: URL, limit: Int64,
        onBytes: @escaping @Sendable (Int64) -> Void
    ) async throws
}

/// How far a model installation has come.
public struct ModelInstallProgress: Sendable, Equatable {
    public enum Phase: Sendable, Equatable {
        /// Checking files that are already on disk.
        case verifying
        case downloading
    }

    public let phase: Phase
    /// Bytes of the model that are verified or downloaded so far.
    public let completedByteCount: Int64
    public let totalByteCount: Int64

    public init(phase: Phase, completedByteCount: Int64, totalByteCount: Int64) {
        self.phase = phase
        self.completedByteCount = completedByteCount
        self.totalByteCount = totalByteCount
    }

    /// Share of the model that is in place, 0...1.
    public var fraction: Double {
        totalByteCount > 0 ? min(1, Double(completedByteCount) / Double(totalByteCount)) : 1
    }
}

/// Why a model could not be installed.
public enum ModelStoreError: Error, Equatable {
    /// The file could not be fetched after all attempts. What was received stays on disk, so the next try resumes.
    case downloadFailed(file: String, reason: String)
    /// The downloaded file did not have the pinned SHA-256 after all attempts. It was deleted.
    case checksumMismatch(file: String, expected: String, actual: String)

    /// Short text for display.
    public var message: String {
        switch self {
        case .downloadFailed(let file, let reason):
            "Could not download the speech model (\(file): \(reason)). Check the connection and try again."
        case .checksumMismatch(let file, _, _):
            "The downloaded speech model failed verification (\(file)) and was discarded. Try again."
        }
    }
}

/// Installs and verifies models in a directory.
public struct ModelStore: Sendable {
    /// Directory that holds one subdirectory per model.
    public let directory: URL
    /// How often one file is tried before the installation fails.
    public let maximumAttempts: Int
    private let transport: any ModelTransport
    private let retryDelay: @Sendable (Int) async throws -> Void

    /// - Parameters:
    ///   - directory: Where models are kept; see `defaultDirectory`.
    ///   - maximumAttempts: Tries per file, at least 1.
    ///   - retryDelay: Waits before retry number `n` (1 for the first retry). Defaults to 1 s, 2 s, 4 s, ...
    public init(
        directory: URL, transport: any ModelTransport, maximumAttempts: Int = 4,
        retryDelay: @escaping @Sendable (Int) async throws -> Void = ModelStore.exponentialBackoff
    ) {
        self.directory = directory
        self.transport = transport
        self.maximumAttempts = max(1, maximumAttempts)
        self.retryDelay = retryDelay
    }

    /// `Application Support/Reecho/Models` in the user's home: outside the app bundle and the repository.
    public static var defaultDirectory: URL {
        let base =
            FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Reecho", isDirectory: true)
            .appendingPathComponent("Models", isDirectory: true)
    }

    /// Waits 1 s before the first retry and doubles the wait for each further one.
    public static let exponentialBackoff: @Sendable (Int) async throws -> Void = { retry in
        try await Task.sleep(for: .seconds(1 << min(max(retry, 1) - 1, 5)))
    }

    /// Where the files of `manifest` are kept.
    public func directory(for manifest: ModelManifest) -> URL {
        directory.appendingPathComponent(manifest.id, isDirectory: true)
    }

    /// Whether every file of `manifest` is on disk with the expected size. Cheap; does not check content.
    public func hasFiles(of manifest: ModelManifest) -> Bool {
        let root = directory(for: manifest)
        return manifest.files.allSatisfy { Self.size(of: root.appendingPathComponent($0.path)) == $0.byteCount }
    }

    /// Checks a local file without downloading or changing anything.
    public func verifiedFile(_ file: ModelFile, in manifest: ModelManifest) -> URL? {
        let url = directory(for: manifest).appendingPathComponent(file.path)
        return isVerified(url, as: file) ? url : nil
    }

    /// Makes sure every file of `manifest` is on disk with the pinned SHA-256, downloading what is
    /// missing or damaged.
    /// - Returns: The directory that holds the verified files.
    /// - Throws: `ModelStoreError`, or `CancellationError` when the task is cancelled.
    @discardableResult
    public func install(
        _ manifest: ModelManifest, onProgress: @escaping @Sendable (ModelInstallProgress) -> Void = { _ in }
    ) async throws -> URL {
        let root = directory(for: manifest)
        let total = manifest.totalByteCount
        var completed: Int64 = 0
        for file in manifest.files {
            try Task.checkCancellation()
            let destination = root.appendingPathComponent(file.path)
            onProgress(ModelInstallProgress(phase: .verifying, completedByteCount: completed, totalByteCount: total))
            if !isVerified(destination, as: file) {
                try? FileManager.default.removeItem(at: destination)
                let base = completed
                try await download(file, to: destination, in: root) { received in
                    onProgress(
                        ModelInstallProgress(
                            phase: .downloading, completedByteCount: base + min(received, file.byteCount),
                            totalByteCount: total))
                }
            }
            completed += file.byteCount
        }
        onProgress(ModelInstallProgress(phase: .verifying, completedByteCount: total, totalByteCount: total))
        return root
    }

    /// Deletes the files of `manifest`, including partial downloads.
    public func remove(_ manifest: ModelManifest) throws {
        let root = directory(for: manifest)
        guard FileManager.default.fileExists(atPath: root.path) else { return }
        try FileManager.default.removeItem(at: root)
    }

    private func isVerified(_ url: URL, as file: ModelFile) -> Bool {
        guard Self.size(of: url) == file.byteCount else { return false }
        return (try? FileDigest.sha256Hex(ofFileAt: url)) == file.sha256
    }

    private func download(
        _ file: ModelFile, to destination: URL, in root: URL, onBytes: @escaping @Sendable (Int64) -> Void
    ) async throws {
        // Partial downloads live beside the model so a restart of the app can resume them.
        let partial = root.appendingPathComponent(".partial", isDirectory: true).appendingPathComponent(file.path)
        var failure = ModelStoreError.downloadFailed(file: file.path, reason: "not attempted")
        for attempt in 1...maximumAttempts {
            if attempt > 1 { try await retryDelay(attempt - 1) }
            try Task.checkCancellation()
            do {
                try FileManager.default.createDirectory(
                    at: partial.deletingLastPathComponent(), withIntermediateDirectories: true)
                var received = Self.size(of: partial) ?? 0
                if received > file.byteCount {
                    try FileManager.default.removeItem(at: partial)
                    received = 0
                }
                if received < file.byteCount {
                    try await transport.fetch(
                        file.url, resumingAt: received, into: partial, limit: file.byteCount, onBytes: onBytes)
                }
                received = Self.size(of: partial) ?? 0
                guard received == file.byteCount else {
                    throw ModelStoreError.downloadFailed(
                        file: file.path, reason: "received \(received) of \(file.byteCount) bytes")
                }
                let actual = try FileDigest.sha256Hex(ofFileAt: partial)
                guard actual == file.sha256 else {
                    try FileManager.default.removeItem(at: partial)
                    throw ModelStoreError.checksumMismatch(file: file.path, expected: file.sha256, actual: actual)
                }
                try FileManager.default.createDirectory(
                    at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Task.checkCancellation()
                try FileManager.default.moveItem(at: partial, to: destination)
                return
            } catch let error as ModelStoreError {
                failure = error
            } catch {
                if error is CancellationError || Task.isCancelled { throw CancellationError() }
                failure = .downloadFailed(file: file.path, reason: error.localizedDescription)
            }
        }
        throw failure
    }

    private static func size(of url: URL) -> Int64? {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attributes?[.size] as? NSNumber)?.int64Value
    }
}
