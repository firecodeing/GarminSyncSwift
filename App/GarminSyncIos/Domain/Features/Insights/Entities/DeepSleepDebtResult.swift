import Foundation

/// Deep Sleep Debt (S1): the 7-night average deep minutes against the
/// 30-night baseline median.
struct DeepSleepDebtResult: Equatable, Sendable {
    let averageDeepMinutes: Double
    let baselineDeepMinutes: Double
    /// Baseline minus average; positive means a deficit.
    let deficitMinutes: Double
}
