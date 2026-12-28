import Domain
import Foundation

/// Shared sleep-score derivations of the dashboard sleep card and the
/// sleep detail hero: the score fallback rule (the session's persisted
/// score, else the latest assessment's) and the score-plus-band badge.
enum SleepScoreContent {
    /// The night's score: the session's own score, falling back to the
    /// assessment score; nil without either.
    static func score(
        session: MyDayStatsSnapshot.SleepSession?,
        assessment: MyDayStatsSnapshot.SleepAssessment?
    ) -> Int? {
        session?.overallScore ?? assessment?.overallScore
    }

    /// The score-plus-band badge, e.g. "84 good", tinted by the band.
    static func badge(score: Int) -> StatusBadge {
        switch score {
        case 80...:
            return StatusBadge(
                text: String(format: NSLocalizedString("%d good", comment: "Sleep score badge: good band"), score),
                tint: .good
            )
        case 60..<80:
            return StatusBadge(
                text: String(format: NSLocalizedString("%d fair", comment: "Sleep score badge: fair band"), score),
                tint: .info
            )
        default:
            return StatusBadge(
                text: String(format: NSLocalizedString("%d poor", comment: "Sleep score badge: poor band"), score),
                tint: .warn
            )
        }
    }
}
