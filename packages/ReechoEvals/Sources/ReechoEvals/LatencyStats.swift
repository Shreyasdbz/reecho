// LatencyStats.swift
// Percentiles over a set of latency samples.

/// Summary of latency samples in milliseconds.
public struct LatencyStats: Codable, Sendable, Equatable {
    public let count: Int
    public let p50: Double
    public let p95: Double
    public let maximum: Double

    /// - Returns: `nil` when there are no samples.
    public init?(_ samples: [Double]) {
        guard !samples.isEmpty else { return nil }
        let sorted = samples.sorted()
        count = sorted.count
        p50 = Self.percentile(0.5, of: sorted)
        p95 = Self.percentile(0.95, of: sorted)
        maximum = sorted[sorted.count - 1]
    }

    /// The `fraction` quantile of ascending `sorted`, linearly interpolated between neighbours.
    public static func percentile(_ fraction: Double, of sorted: [Double]) -> Double {
        guard let last = sorted.last else { return 0 }
        let position = min(max(fraction, 0), 1) * Double(sorted.count - 1)
        let lower = Int(position)
        guard lower + 1 < sorted.count else { return last }
        return sorted[lower] + (sorted[lower + 1] - sorted[lower]) * (position - Double(lower))
    }
}
