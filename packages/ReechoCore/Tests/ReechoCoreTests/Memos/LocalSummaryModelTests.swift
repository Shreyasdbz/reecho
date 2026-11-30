#if os(macOS)
    import CryptoKit
    import Foundation
    import Testing

    @testable import ReechoCore

    @MainActor
    @Suite struct LocalSummaryModelTests {
        @Test func onlyExplicitInstallMakesFallbackAvailableAndAppleStillWins() async throws {
            let fixture = try Fixture()
            defer { fixture.cleanUp() }
            let transport = Transport(data: fixture.data)
            let installation = fixture.installation(transport: transport)
            #expect(installation.state == .checking)
            await installation.checkLocalFiles()
            #expect(installation.state == .notInstalled)
            #expect(await transport.requests == 0)
            #expect(installation.provider.availability == .unavailable)

            await installation.install()
            #expect(installation.state == .installed)
            #expect(installation.hasFiles)
            #expect(await transport.requests == 1)
            let source = try SummarySource(transcript: "Bring the blueprints.", passages: nil, memo: VoiceMemo())
            let unavailable = StubSummaryProvider(id: "apple", availability: .modelNotReady) { _, _ in
                throw SummaryError.unavailable
            }
            let fallback = try await SummaryGenerator(providers: [unavailable, installation.provider])
                .generate(from: source)
            #expect(fallback.providerID == fixture.id)
            #expect(fallback.overview.map(\.text) == ["Bring the blueprints."])
            let apple = StubSummaryProvider(id: "apple", availability: .available) { excerpts, _ in
                SummarySelection(overview: excerpts.map(\.id), keyPoints: [])
            }
            let preferred = try await SummaryGenerator(providers: [apple, installation.provider]).generate(from: source)
            #expect(preferred.providerID == apple.id)

            let reopened = fixture.installation(transport: transport)
            await reopened.checkLocalFiles()
            #expect(reopened.state == .installed)
            #expect(await transport.requests == 1)
            try installation.remove()
            #expect(installation.state == .notInstalled)
            #expect(!installation.hasFiles)
            #expect(installation.provider.availability == .unavailable)
        }

        @Test func checksumFailureDoesNotEnableInferenceOrLeaveTheBadFile() async throws {
            let fixture = try Fixture()
            defer { fixture.cleanUp() }
            let transport = Transport(data: Data(repeating: 0, count: fixture.data.count))
            let installation = fixture.installation(transport: transport)
            await installation.checkLocalFiles()
            await installation.install()
            #expect(
                installation.state == .failed("The downloaded file failed verification and was discarded. Try again."))
            #expect(installation.provider.availability == .unavailable)
            let reopened = fixture.installation(transport: transport)
            await reopened.checkLocalFiles()
            #expect(reopened.state == .notInstalled)
            #expect(await transport.requests == 1)
            try installation.remove()
            #expect(!installation.hasFiles)
        }

        @Test func cancelKeepsFallbackUnavailableAndAllowsDeletingPartialBytes() async throws {
            let fixture = try Fixture()
            defer { fixture.cleanUp() }
            let transport = Transport(data: fixture.data, pauses: true)
            let installation = fixture.installation(transport: transport)
            await installation.checkLocalFiles()
            let install = Task { await installation.install() }
            await transport.started()
            #expect(installation.isInstalling)
            installation.cancel()
            await install.value
            #expect(installation.state == .notInstalled)
            #expect(installation.provider.availability == .unavailable)
            #expect(installation.hasFiles)
            try installation.remove()
            #expect(!installation.hasFiles)
        }

        @Test func cancellationAfterAllBytesArriveLeavesOnlyResumableData() async throws {
            let fixture = try Fixture()
            defer { fixture.cleanUp() }
            let transport = Transport(data: fixture.data, cancelsAfterFetch: true)
            let installation = fixture.installation(transport: transport)
            await installation.checkLocalFiles()
            await installation.install()
            #expect(installation.state == .notInstalled)
            #expect(installation.provider.availability == .unavailable)

            let reopened = fixture.installation(transport: transport)
            await reopened.checkLocalFiles()
            #expect(reopened.state == .notInstalled)
            #expect(reopened.provider.availability == .unavailable)
            await reopened.install()
            #expect(reopened.state == .installed)
            #expect(await transport.requests == 1)
        }

        @Test func externalDeletionAllowsReinstallWithoutRestart() async throws {
            let fixture = try Fixture()
            defer { fixture.cleanUp() }
            let transport = Transport(data: fixture.data)
            let installation = fixture.installation(transport: transport)
            await installation.checkLocalFiles()
            await installation.install()
            #expect(installation.state == .installed)

            try FileManager.default.removeItem(at: fixture.directory.appendingPathComponent(fixture.id))
            #expect(installation.provider.availability == .unavailable)
            installation.refreshLocalFiles()
            #expect(installation.state == .notInstalled)
            #expect(!installation.hasFiles)
            #expect(await transport.requests == 1)

            await installation.install()
            #expect(installation.state == .installed)
            #expect(installation.provider.availability == .available)
            #expect(await transport.requests == 2)
        }

        @Test func unsupportedHardwareNeverInstallsEvenOnRequest() async throws {
            let fixture = try Fixture()
            defer { fixture.cleanUp() }
            let transport = Transport(data: fixture.data)
            let installation = fixture.installation(transport: transport, supported: false)
            await installation.checkLocalFiles()
            await installation.install()
            #expect(installation.state == .unsupported)
            #expect(await transport.requests == 0)
        }

        private struct Fixture {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let id = "fixture-summary"
            let data = Data("verified-model".utf8)

            init() throws {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            }

            @MainActor func installation(transport: Transport, supported: Bool = true) -> SummaryModelInstallation {
                let file = ModelFile(
                    path: "model.gguf", url: URL(string: "https://example.com/model.gguf")!,
                    sha256: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined(),
                    byteCount: Int64(data.count))
                return SummaryModelInstallation(
                    supported: supported, runtime: Runtime(expected: data),
                    store: ModelStore(directory: directory, transport: transport, maximumAttempts: 1),
                    file: file, id: id)
            }

            func cleanUp() { try? FileManager.default.removeItem(at: directory) }
        }

        private struct Runtime: LocalSummaryRuntime {
            let expected: Data

            func select(model: URL, from excerpts: [SummaryExcerpt], meeting: Bool) async throws -> SummarySelection {
                #expect(try Data(contentsOf: model) == expected)
                return SummarySelection(overview: excerpts.map(\.id), keyPoints: [999])
            }
        }

        private actor Transport: ModelTransport {
            private(set) var requests = 0
            let data: Data
            let pauses: Bool
            let cancelsAfterFetch: Bool
            let (events, signal) = AsyncStream<Void>.makeStream()

            init(data: Data, pauses: Bool = false, cancelsAfterFetch: Bool = false) {
                self.data = data
                self.pauses = pauses
                self.cancelsAfterFetch = cancelsAfterFetch
            }

            func started() async {
                for await _ in events { return }
            }

            func fetch(
                _ url: URL, resumingAt offset: Int64, into destination: URL, limit: Int64,
                onBytes: @escaping @Sendable (Int64) -> Void
            ) async throws {
                requests += 1
                let bytes = pauses ? Data(data.prefix(1)) : data
                try bytes.write(to: destination)
                onBytes(Int64(bytes.count))
                signal.yield(())
                if pauses { try await Task.sleep(for: .seconds(60)) }
                if cancelsAfterFetch { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
    }
#endif
