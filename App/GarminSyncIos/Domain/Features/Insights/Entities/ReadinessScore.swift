import Foundation

/// Training Readiness Score (R1): weighted 0–100 composite with its band
/// and the five component sub-scores.
struct ReadinessScore: Equatable, Sendable {
    /// Composite score, 0–100.
    let score: Int
    let hrvSubScore: Int
    let rhrSubScore: Int
    let sleepSubScore: Int
    let loadSubScore: Int
    let recoverySubScore: Int

    /// Band: 80–100 Ready, 60–79 Moderate, 0–59 Recover.
    var band: ReadinessBand {
        if score >= 80 { return .ready }
        if score >= 60 { return .moderate }
        return .recover
    }
}
