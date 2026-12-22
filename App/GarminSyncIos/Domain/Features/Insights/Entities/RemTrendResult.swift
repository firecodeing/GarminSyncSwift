import Foundation

/// REM Trend (S3): last night's REM share against the 30-night baseline.
struct RemTrendResult: Equatable, Sendable {
    /// Last night's REM share in percent.
    let lastRemPercent: Double
    /// 30-night baseline median REM share in percent.
    let baselineRemPercent: Double
    /// Baseline minus last night, in percentage points.
    let dropPoints: Double
}
