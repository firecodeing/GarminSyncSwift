import Foundation

/// Deep Sleep Debt (S1): the 7-night average deep minutes against the
/// 30-night baseline median.
public struct DeepSleepDebtResult: Equatable, Sendable {
    public let averageDeepMinutes: Double
    public let baselineDeepMinutes: Double
    /// Baseline minus average; positive means a deficit.
    public let deficitMinutes: Double
}
