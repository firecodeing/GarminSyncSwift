import Foundation

/// REM Trend (S3): last night's REM share against the 30-night baseline.
public struct RemTrendResult: Equatable, Sendable {
    /// Last night's REM share in percent.
    public let lastRemPercent: Double
    /// 30-night baseline median REM share in percent.
    public let baselineRemPercent: Double
    /// Baseline minus last night, in percentage points.
    public let dropPoints: Double
}
