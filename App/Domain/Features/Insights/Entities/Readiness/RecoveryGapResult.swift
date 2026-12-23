import Foundation

/// Recovery Gap (A3): suppressed nocturnal-HRV nights after hard training.
public struct RecoveryGapResult: Equatable, Sendable {
    /// Suppressed nights within the trailing 7 days.
    public let suppressedNights: Int
    /// 30-night baseline median nocturnal HRV.
    public let baselineHrv: Double
}
