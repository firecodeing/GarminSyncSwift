import Foundation

/// Sleep→Performance Correlation (S2): Pearson correlation between nightly
/// sleep quality and next-day workload.
public struct SleepPerformanceResult: Equatable, Sendable {
    public let pearson: Double
    public let pairCount: Int
}
