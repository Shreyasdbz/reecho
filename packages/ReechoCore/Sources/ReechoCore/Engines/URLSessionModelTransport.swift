// URLSessionModelTransport.swift
// Downloads model files over HTTPS with URLSession, resuming with an HTTP
// Range request. This is the only network code in Reecho (ADR 0003, ADR 0004).

#if canImport(Darwin)
    import Foundation

    /// Errors raised by `URLSessionModelTransport`.
    public enum ModelTransportError: Error, Equatable, LocalizedError {
        /// The server answered with a status other than 200 or 206.
        case unexpectedStatus(Int)
        /// The server resumed at a different byte than was asked for.
        case unexpectedRange(String)

        public var errorDescription: String? {
            switch self {
            case .unexpectedStatus(let code): "server answered with HTTP status \(code)"
            case .unexpectedRange(let range): "server resumed at an unexpected position (\(range))"
            }
        }
    }

    /// `ModelTransport` over URLSession.
    public struct URLSessionModelTransport: ModelTransport {
        private let makeConfiguration: @Sendable () -> URLSessionConfiguration

        /// - Parameter configuration: Builds the session configuration for each download. The default keeps
        ///   no cookies, cache or credentials.
        public init(configuration: @escaping @Sendable () -> URLSessionConfiguration = { .ephemeral }) {
            makeConfiguration = configuration
        }

        public func fetch(
            _ url: URL, resumingAt offset: Int64, into destination: URL,
            onBytes: @escaping @Sendable (Int64) -> Void
        ) async throws {
            var request = URLRequest(url: url)
            if offset > 0 { request.setValue("bytes=\(offset)-", forHTTPHeaderField: "Range") }
            let writer = DownloadWriter(destination: destination, offset: offset, onBytes: onBytes)
            let session = URLSession(configuration: makeConfiguration(), delegate: writer, delegateQueue: nil)
            defer { session.finishTasksAndInvalidate() }
            let task = session.dataTask(with: request)
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    writer.continuation = continuation
                    task.resume()
                }
            } onCancel: {
                task.cancel()
            }
        }
    }

    /// Writes the body of one response to a file. URLSession calls a delegate on a serial queue, and
    /// `continuation` is set before the task starts, so the state needs no further locking.
    private final class DownloadWriter: NSObject, URLSessionDataDelegate, @unchecked Sendable {
        var continuation: CheckedContinuation<Void, any Error>?
        private let destination: URL
        private let offset: Int64
        private let onBytes: @Sendable (Int64) -> Void
        private var handle: FileHandle?
        private var written: Int64 = 0
        private var failure: (any Error)?

        init(destination: URL, offset: Int64, onBytes: @escaping @Sendable (Int64) -> Void) {
            self.destination = destination
            self.offset = offset
            self.onBytes = onBytes
        }

        func urlSession(
            _ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
            completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void
        ) {
            do {
                try open(for: response)
                completionHandler(.allow)
            } catch {
                failure = error
                completionHandler(.cancel)
            }
        }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
            guard failure == nil, let handle else { return }
            do {
                try handle.write(contentsOf: data)
                written += Int64(data.count)
                onBytes(written)
            } catch {
                failure = error
                dataTask.cancel()
            }
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
            try? handle?.close()
            if let failure = failure ?? error {
                continuation?.resume(throwing: failure)
            } else {
                continuation?.resume()
            }
            continuation = nil
        }

        /// Opens the destination at the position the response starts at: the end for a resumed download
        /// (206), the start when the server sends the whole file (200).
        private func open(for response: URLResponse) throws {
            let http = response as? HTTPURLResponse
            let status = http?.statusCode ?? 200
            let resumed = offset > 0 && status == 206
            guard status == 200 || resumed else { throw ModelTransportError.unexpectedStatus(status) }
            if resumed {
                let range = http?.value(forHTTPHeaderField: "Content-Range") ?? ""
                guard range.hasPrefix("bytes \(offset)-") else { throw ModelTransportError.unexpectedRange(range) }
            }
            if !resumed || !FileManager.default.fileExists(atPath: destination.path) {
                try Data().write(to: destination)
            }
            let handle = try FileHandle(forWritingTo: destination)
            written = Int64(try handle.seekToEnd())
            self.handle = handle
        }
    }
#endif
