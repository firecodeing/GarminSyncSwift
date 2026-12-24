import Foundation

/// Training Readiness Score (R1): weighted 0–100 composite with its band
/// and the five component sub-scores.
public struct ReadinessScore: Equatable, Sendable {
    /// Composite score, 0–100.
    public let score: Int
    public let hrvSubScore: Int
    public let rhrSubScore: Int
    public let sleepSubScore: Int
    public let loadSubScore: Int
    public let recoverySubScore: Int

    /// Band: 80–100 Ready, 60–79 Moderate, 0–59 Recover.
    public var band: ReadinessBand {
        if score >= 80 { return .ready }
        if score >= 60 { return .moderate }
        return .recover
    }
}
