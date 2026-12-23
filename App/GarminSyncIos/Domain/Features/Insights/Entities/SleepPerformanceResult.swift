import Foundation

/// Sleep→Performance Correlation (S2): Pearson correlation between nightly
/// sleep quality and next-day workload.
struct SleepPerformanceResult: Equatable, Sendable {
    let pearson: Double
    let pairCount: Int
}
