// URLSessionModelTransportTests.swift
// The HTTP transport against a URLProtocol stub that answers like a file
// server with Range support. No real network is used.

#if canImport(Darwin)
    import Foundation
    import Testing

    @testable import ReechoCore

    /// Answers requests for `https://stub.test/...` from memory.
    final class StubServer: URLProtocol, @unchecked Sendable {
        enum Behaviour {
            /// Serves the content and honours `Range`.
            case ranged(Data)
            /// Always answers 200 with the whole content, as a server without Range support does.
            case whole(Data)
            case status(Int)
            /// Answers 206 for a range that starts somewhere else.
            case wrongRange(Data)
            /// Sends part of the body, then drops the connection.
            case dropAfter(Data, Int)
            case redirect(URL)
        }

        private static let lock = NSLock()
        nonisolated(unsafe) private static var routes: [String: Behaviour] = [:]

        static func route(
            _ path: String, _ behaviour: Behaviour, scheme: String = "https", host: String = "stub.test"
        ) -> URL {
            lock.withLock { routes[path] = behaviour }
            return URL(fileURLWithPath: path).withScheme(scheme, host: host)
        }

        static var configuration: @Sendable () -> URLSessionConfiguration {
            {
                let configuration = URLSessionConfiguration.ephemeral
                configuration.protocolClasses = [StubServer.self]
                return configuration
            }
        }

        override class func canInit(with request: URLRequest) -> Bool { request.url?.host?.hasSuffix(".test") == true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func stopLoading() {}

        override func startLoading() {
            guard let url = request.url, let behaviour = Self.lock.withLock({ Self.routes[url.path] }) else {
                client?.urlProtocol(self, didFailWithError: URLError(.badURL))
                return
            }
            let offset =
                request.value(forHTTPHeaderField: "Range")
                .flatMap { Int($0.dropFirst("bytes=".count).dropLast()) } ?? 0
            switch behaviour {
            case .ranged(let data) where offset > 0:
                let range = "bytes \(offset)-\(data.count - 1)/\(data.count)"
                respond(206, headers: ["Content-Range": range], body: data.dropFirst(offset))
            case .ranged(let data), .whole(let data):
                respond(200, body: data)
            case .status(let code):
                respond(code, body: Data("error page".utf8))
            case .wrongRange(let data):
                respond(206, headers: ["Content-Range": "bytes 0-\(data.count - 1)/\(data.count)"], body: data)
            case .redirect(let target):
                guard
                    let response = HTTPURLResponse(
                        url: url, statusCode: 302, httpVersion: "HTTP/1.1",
                        headerFields: ["Location": target.absoluteString])
                else { return }
                client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: target), redirectResponse: response)
            case .dropAfter(let data, let count):
                respond(200, body: data.prefix(count), failure: URLError(.networkConnectionLost))
            }
        }

        private func respond(
            _ status: Int, headers: [String: String] = [:], body: Data, failure: URLError? = nil
        ) {
            guard let url = request.url,
                let response = HTTPURLResponse(
                    url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)
            else { return }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body))
            if let failure {
                client?.urlProtocol(self, didFailWithError: failure)
            } else {
                client?.urlProtocolDidFinishLoading(self)
            }
        }
    }

    extension URL {
        fileprivate func withScheme(_ scheme: String, host: String) -> URL {
            var components = URLComponents()
            components.scheme = scheme
            components.host = host
            components.path = path
            return components.url ?? self
        }
    }

    private final class ByteLog: @unchecked Sendable {
        private let lock = NSLock()
        private var sizes: [Int64] = []
        func add(_ size: Int64) { lock.withLock { sizes.append(size) } }
        var last: Int64? { lock.withLock { sizes.last } }
    }

    @Suite struct URLSessionModelTransportTests {
        private let transport = URLSessionModelTransport(configuration: StubServer.configuration)
        private let content = Data((0..<10_000).map { UInt8(truncatingIfNeeded: $0 &* 13) })
        private let destination = FileManager.default.temporaryDirectory.appendingPathComponent(
            "reecho-transport-\(UUID().uuidString)")

        private func cleanUp() { try? FileManager.default.removeItem(at: destination) }

        @Test func downloadsAWholeFile() async throws {
            defer { cleanUp() }
            let url = StubServer.route("/whole.bin", .ranged(content))
            let log = ByteLog()
            try await transport.fetch(url, resumingAt: 0, into: destination, limit: .max) { log.add($0) }
            #expect(try Data(contentsOf: destination) == content)
            #expect(log.last == Int64(content.count))
        }

        @Test func resumesWithARangeRequest() async throws {
            defer { cleanUp() }
            let url = StubServer.route("/resume.bin", .ranged(content))
            try content.prefix(4_000).write(to: destination)
            let log = ByteLog()
            try await transport.fetch(url, resumingAt: 4_000, into: destination, limit: .max) { log.add($0) }
            #expect(try Data(contentsOf: destination) == content)
            #expect(log.last == Int64(content.count))
        }

        @Test func startsOverWhenTheServerIgnoresTheRange() async throws {
            defer { cleanUp() }
            let url = StubServer.route("/no-range.bin", .whole(content))
            try Data(repeating: 0xEE, count: 4_000).write(to: destination)
            try await transport.fetch(url, resumingAt: 4_000, into: destination, limit: .max) { _ in }
            #expect(try Data(contentsOf: destination) == content)
        }

        @Test func errorStatusThrowsAndWritesNothing() async throws {
            defer { cleanUp() }
            let url = StubServer.route("/missing.bin", .status(404))
            await #expect(throws: ModelTransportError.unexpectedStatus(404)) {
                try await transport.fetch(url, resumingAt: 0, into: destination, limit: .max) { _ in }
            }
            #expect(!FileManager.default.fileExists(atPath: destination.path))
            #expect(ModelTransportError.unexpectedStatus(404).localizedDescription.contains("404"))
        }

        @Test func resumeAtTheWrongPositionThrowsAndKeepsThePartialFile() async throws {
            defer { cleanUp() }
            let url = StubServer.route("/wrong-range.bin", .wrongRange(content))
            let partial = content.prefix(4_000)
            try partial.write(to: destination)
            let error = await #expect(throws: ModelTransportError.self) {
                try await transport.fetch(url, resumingAt: 4_000, into: destination, limit: .max) { _ in }
            }
            #expect(error?.localizedDescription.contains("unexpected position") == true)
            #expect(try Data(contentsOf: destination) == partial)
        }

        @Test func droppedConnectionThrowsWithoutWritingMoreThanWasSent() async throws {
            defer { cleanUp() }
            let url = StubServer.route("/drop.bin", .dropAfter(content, 2_500))
            await #expect(throws: URLError.self) {
                try await transport.fetch(url, resumingAt: 0, into: destination, limit: .max) { _ in }
            }
            let received = (try? Data(contentsOf: destination)) ?? Data()
            #expect(received == content.prefix(received.count))
            #expect(received.count <= 2_500)
        }

        @Test func stopsWhenTheServerSendsMoreThanTheLimit() async throws {
            defer { cleanUp() }
            let url = StubServer.route("/large.bin", .ranged(content))
            let error = await #expect(throws: ModelTransportError.self) {
                try await transport.fetch(url, resumingAt: 0, into: destination, limit: 100) { _ in }
            }
            #expect(error == .tooLarge(limit: 100))
            #expect(((try? Data(contentsOf: destination)) ?? Data()).count <= 100)
        }

        @Test func followsARedirectToAnAllowedDomain() async throws {
            defer { cleanUp() }
            let target = StubServer.route("/cdn.bin", .ranged(content), host: "eu.cdn.test")
            let url = StubServer.route("/moved.bin", .redirect(target))
            let allowing = URLSessionModelTransport(
                redirectDomains: ["cdn.test"], configuration: StubServer.configuration)
            try await allowing.fetch(url, resumingAt: 0, into: destination, limit: .max) { _ in }
            #expect(try Data(contentsOf: destination) == content)
        }

        @Test func refusesARedirectToAnotherHostOrAwayFromHTTPS() async throws {
            defer { cleanUp() }
            let elsewhere = StubServer.route("/elsewhere.bin", .ranged(content), host: "notcdn.test")
            let plain = StubServer.route("/plain.bin", .ranged(content), scheme: "http")
            let allowing = URLSessionModelTransport(
                redirectDomains: ["cdn.test"], configuration: StubServer.configuration)
            for (path, target) in [("/to-elsewhere.bin", elsewhere), ("/to-plain.bin", plain)] {
                let url = StubServer.route(path, .redirect(target))
                let error = await #expect(throws: ModelTransportError.self) {
                    try await allowing.fetch(url, resumingAt: 0, into: destination, limit: .max) { _ in }
                }
                #expect(error == .redirectNotAllowed(target.host ?? ""))
                #expect(!FileManager.default.fileExists(atPath: destination.path))
            }
        }

        @Test func unwritableDestinationThrows() async throws {
            let url = StubServer.route("/unwritable.bin", .ranged(content))
            let nowhere = URL(fileURLWithPath: "/nonexistent-reecho-dir/file.bin")
            await #expect(throws: (any Error).self) {
                try await transport.fetch(url, resumingAt: 0, into: nowhere, limit: .max) { _ in }
            }
        }

        @Test func storeInstallsThroughTheTransport() async throws {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(
                "reecho-http-store-\(UUID().uuidString)", isDirectory: true)
            defer { try? FileManager.default.removeItem(at: root) }
            let url = StubServer.route("/model/weights.bin", .ranged(content))
            var digest = PortableSHA256()
            digest.update(content)
            let manifest = ModelManifest(
                id: "http-model",
                files: [
                    ModelFile(
                        path: "weights.bin", url: url, sha256: digest.finalizeHex(), byteCount: Int64(content.count))
                ])
            let store = ModelStore(directory: root, transport: transport) { _ in }
            // A partial file from an earlier run is resumed, not downloaded again.
            let partial = store.directory(for: manifest).appendingPathComponent(".partial/weights.bin")
            try FileManager.default.createDirectory(
                at: partial.deletingLastPathComponent(), withIntermediateDirectories: true)
            try content.prefix(6_000).write(to: partial)
            let directory = try await store.install(manifest)
            #expect(try Data(contentsOf: directory.appendingPathComponent("weights.bin")) == content)
        }
    }
#endif
