#if os(macOS)
    import Foundation
    import Observation

    public protocol LocalSummaryRuntime: Sendable {
        func summarize(model: URL, request: SummaryRequest) async throws -> String
    }

    public enum SummaryModelArtifact {
        public static let file = ModelFile(
            path: "qwen2.5-1.5b-instruct-q4_k_m.gguf",
            url: URL(
                string: "https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/"
                    + "91cad51170dc346986eccefdc2dd33a9da36ead9/qwen2.5-1.5b-instruct-q4_k_m.gguf")!,
            sha256: "6a1a2eb6d15622bf3c96857206351ba97e1af16c30d7a74ee38970e434e9407e",
            byteCount: 1_117_320_736)
        public static let id = "qwen2.5-1.5b-instruct-q4_k_m"
        public static let store = ModelStore(
            directory: ModelStore.defaultDirectory,
            transport: URLSessionModelTransport(redirectDomains: ["hf.co", "huggingface.co"]))
    }

    public struct DownloadedSummaryProvider: SummaryProvider {
        public let id: String
        private let readiness: SummaryModelReadiness
        private let runtime: any LocalSummaryRuntime

        fileprivate init(id: String, readiness: SummaryModelReadiness, runtime: any LocalSummaryRuntime) {
            self.id = id
            self.readiness = readiness
            self.runtime = runtime
        }

        public var availability: SummaryAvailability { readiness.file == nil ? .unavailable : .available }

        /// The already-installed, verified model shared with other local inference.
        public var verifiedModelURL: URL? { readiness.file }

        public func summarize(_ request: SummaryRequest) async throws -> String {
            guard let file = readiness.file else { throw SummaryError.unavailable }
            return try await runtime.summarize(model: file, request: request)
        }
    }

    private final class SummaryModelReadiness: @unchecked Sendable {
        private let lock = NSLock()
        private var verified: URL?

        var file: URL? {
            guard let url = lock.withLock({ verified }), FileManager.default.fileExists(atPath: url.path)
            else { return nil }
            return url
        }

        func update(_ url: URL?) { lock.withLock { verified = url } }
    }

    @MainActor
    @Observable
    public final class SummaryModelInstallation {
        public enum State: Equatable, Sendable {
            case unsupported, checking, notInstalled
            case installing(ModelInstallProgress?)
            case installed
            case failed(String)
        }

        public private(set) var state: State
        public let provider: DownloadedSummaryProvider
        public let byteCount: Int64
        private let file: ModelFile
        private let manifest: ModelManifest
        private let store: ModelStore
        private let readiness: SummaryModelReadiness
        @ObservationIgnored private var work: Task<Void, Never>?

        public init(
            supported: Bool, runtime: any LocalSummaryRuntime, store: ModelStore = SummaryModelArtifact.store,
            file: ModelFile = SummaryModelArtifact.file, id: String = SummaryModelArtifact.id
        ) {
            let readiness = SummaryModelReadiness()
            self.readiness = readiness
            self.store = store
            self.file = file
            self.byteCount = file.byteCount
            manifest = ModelManifest(id: id, files: [file])
            provider = DownloadedSummaryProvider(id: id, readiness: readiness, runtime: runtime)
            state = supported ? .checking : .unsupported
        }

        public func checkLocalFiles() async {
            guard state == .checking, work == nil else { return }
            let store = self.store
            let manifest = self.manifest
            let file = self.file
            let verification = Task.detached(priority: .utility) { store.verifiedFile(file, in: manifest) }
            let work = Task {
                let url = await verification.value
                readiness.update(url)
                state = url == nil ? .notInstalled : .installed
                self.work = nil
            }
            self.work = work
            await work.value
        }

        public var isInstalling: Bool {
            if case .installing = state { return true }
            return false
        }

        public var hasFiles: Bool {
            guard state != .unsupported, state != .checking else { return false }
            return FileManager.default.fileExists(atPath: store.directory(for: manifest).path)
        }

        /// Forget an installed model that was removed outside the app.
        public func refreshLocalFiles() {
            guard state == .installed, readiness.file == nil else { return }
            readiness.update(nil)
            state = .notInstalled
        }

        public func install() async {
            refreshLocalFiles()
            guard work == nil else { return }
            switch state {
            case .notInstalled, .failed: break
            default: return
            }
            state = .installing(nil)
            let work = Task {
                let (updates, continuation) = AsyncStream.makeStream(
                    of: ModelInstallProgress.self, bufferingPolicy: .bufferingNewest(1))
                let progress = Task {
                    for await update in updates { state = .installing(update) }
                }
                defer { self.work = nil }
                let result: Result<URL, Error>
                do {
                    result = .success(try await store.install(manifest) { continuation.yield($0) })
                } catch {
                    result = .failure(error)
                }
                continuation.finish()
                await progress.value
                switch result {
                case .success(let directory) where !Task.isCancelled:
                    readiness.update(directory.appendingPathComponent(file.path))
                    state = .installed
                case .success:
                    do {
                        try store.remove(manifest)
                        state = .notInstalled
                    } catch {
                        state = .failed("Couldn’t remove the cancelled download. Delete it in Models and try again.")
                    }
                case .failure(is CancellationError):
                    state = .notInstalled
                case .failure(let error):
                    if case .checksumMismatch = error as? ModelStoreError {
                        state = .failed("The downloaded file failed verification and was discarded. Try again.")
                    } else {
                        state = .failed("Couldn’t download the summary model. Check your connection and try again.")
                    }
                }
            }
            self.work = work
            await work.value
        }

        public func cancel() {
            guard isInstalling else { return }
            work?.cancel()
        }

        public func remove() throws {
            guard work == nil, hasFiles else { return }
            try store.remove(manifest)
            readiness.update(nil)
            state = .notInstalled
        }
    }
#endif
