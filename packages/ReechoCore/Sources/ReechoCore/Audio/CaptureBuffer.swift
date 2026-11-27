// CaptureBuffer.swift
// Collects mono samples from an audio callback thread while a recording is in
// progress and hands them over as a pipeline payload when it ends. Holds no
// reference to audio hardware, so it is testable with synthetic blocks.

import Foundation

/// Thread-safe store for the samples of one recording.
public final class CaptureBuffer: @unchecked Sendable {
    /// Sample rate of the appended samples in hertz.
    public let sampleRate: Double
    /// Samples beyond this count are dropped, which bounds memory for a recording left running.
    public let maximumSampleCount: Int

    private let lock = NSLock()
    private var samples: [Float] = []

    /// - Parameter maximumDuration: Longest recording kept, in seconds.
    public init(sampleRate: Double, maximumDuration: Double = 600) {
        self.sampleRate = sampleRate
        self.maximumSampleCount = max(0, Int(sampleRate * maximumDuration))
    }

    /// Appends one block of mono samples.
    /// - Returns: The level of the block, measured whether or not the block was stored.
    @discardableResult
    public func append(_ block: [Float]) -> AudioLevel {
        lock.lock()
        samples.append(contentsOf: block.prefix(max(0, maximumSampleCount - samples.count)))
        lock.unlock()
        return AudioLevel(samples: block)
    }

    /// Length of the recording so far, in seconds.
    public var duration: Double {
        lock.lock()
        defer { lock.unlock() }
        return sampleRate > 0 ? Double(samples.count) / sampleRate : 0
    }

    /// Everything recorded so far, as the input of a pipeline run.
    public func payload() -> PipelinePayload {
        lock.lock()
        defer { lock.unlock() }
        return PipelinePayload(samples: samples, sampleRate: sampleRate)
    }
}
