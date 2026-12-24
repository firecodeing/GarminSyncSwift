import Domain
import Foundation
import SwiftUI

/// Pure presentation content of the insights list cards and the six
/// insight detail screens (plan sections 5.8–5.9 and 6): every badge,
/// takeaway and insight message is a pure function of the insight result,
/// shared by `InsightsScreen` and the detail screens so a card and its
/// detail page never drift apart. Takeaways state only what the data
/// supports; a sentence that cannot be stated honestly is nil and the
/// line stays hidden — never a generic filler sentence.
enum InsightsCardContent {
    /// One weighted readiness component row: the component label with its
    /// weight, and the sub-score of 100.
    struct ReadinessComponentRow: Equatable, Sendable {
        let label: String
        let value: String
    }

    /// The contested-ACWR caveat, kept verbatim (plan section 5.8) — it
    /// renders as an insight-card body on the list and the detail page.
    static var acwrCaveat: String {
        String(localized: "ACWR is scientifically contested and is not an injury predictor.")
    }

    // MARK: - Readiness

    /// The readiness band badge: Ready is positive, Moderate is neutral,
    /// Recover is a warning.
    static func readinessBandBadge(for band: ReadinessBand) -> StatusBadge {
        switch band {
        case .ready:
            return StatusBadge(text: String(localized: "Ready"), tint: .good)
        case .moderate:
            return StatusBadge(text: String(localized: "Moderate"), tint: .info)
        case .recover:
            return StatusBadge(text: String(localized: "Recover"), tint: .warn)
        }
    }

    /// The readiness takeaway naming the strongest of the five weighted
    /// sub-scores (first in the fixed order wins ties).
    static func readinessTakeaway(for score: ReadinessScore) -> String {
        let components: [(name: String, value: Int)] = [
            (String(localized: "Sleep"), score.sleepSubScore),
            (String(localized: "HRV"), score.hrvSubScore),
            (String(localized: "Resting heart rate"), score.rhrSubScore),
            (String(localized: "Training load"), score.loadSubScore),
            // swiftformat keeps this literal's trailing comma (--commas always)
            // swiftlint:disable:next trailing_comma
            (String(localized: "Recovery"), score.recoverySubScore),
        ]
        var strongest = components[0]
        for component in components.dropFirst() where component.value > strongest.value {
            strongest = component
        }
        return String(
            format: NSLocalizedString(
                "%@ is your strongest component.",
                comment: "Readiness takeaway: strongest sub-score"
            ),
            strongest.name
        )
    }

    /// Plain-language restatement of the readiness band for the insight
    /// card on the detail page.
    static func readinessInsightMessage(for score: ReadinessScore) -> String {
        switch score.band {
        case .ready:
            return String(localized: "You are ready to train today.")
        case .moderate:
            return String(localized: "Moderate readiness — keep today's intensity manageable.")
        case .recover:
            return String(localized: "Recover today — prioritize sleep and easy movement.")
        }
    }

    /// The five weighted component rows in display order (HRV, resting
    /// HR, sleep, load, recovery), each labeled with its weight.
    static func readinessComponentRows(for score: ReadinessScore) -> [ReadinessComponentRow] {
        [
            .init(
                label: componentLabel(String(localized: "HRV"), weight: 30),
                value: componentValue(score.hrvSubScore)
            ),
            .init(
                label: componentLabel(String(localized: "Resting HR"), weight: 20),
                value: componentValue(score.rhrSubScore)
            ),
            .init(
                label: componentLabel(String(localized: "Sleep"), weight: 25),
                value: componentValue(score.sleepSubScore)
            ),
            .init(
                label: componentLabel(String(localized: "Load"), weight: 15),
                value: componentValue(score.loadSubScore)
            ),
            .init(
                label: componentLabel(String(localized: "Recovery"), weight: 10),
                value: componentValue(score.recoverySubScore)
                // swiftformat keeps this literal's trailing comma (--commas always)
                // swiftlint:disable:next trailing_comma
            ),
        ]
    }

    private static func componentLabel(_ name: String, weight: Int) -> String {
        String(
            format: NSLocalizedString("%@ · %d%% weight", comment: "Component name and weight"),
            name,
            weight
        )
    }

    private static func componentValue(_ subScore: Int) -> String {
        String(
            format: NSLocalizedString("%d of 100", comment: "Component sub-score"),
            subScore
        )
    }

    // MARK: - A1 Training load

    /// The ACWR band badge: a sustainable ratio is positive, a spike or a
    /// collapsed workload is a warning, the intermediate band is neutral.
    static func trainingLoadBadge(for result: TrainingLoadResult) -> StatusBadge {
        let tint: StatusBadge.Tint
        switch result.band {
        case .sustainable:
            tint = .good
        case .intermediate:
            tint = .info
        case .high, .low:
            tint = .warn
        }
        return StatusBadge(text: AcwrBandMapper.label(for: result.band), tint: tint)
    }

    /// The training load takeaway from the band; the intermediate band
    /// states nothing honest, so the line stays hidden.
    static func trainingLoadTakeaway(for result: TrainingLoadResult) -> String? {
        switch result.band {
        case .high:
            return String(localized: "Your acute workload is running above your chronic baseline.")
        case .low:
            return String(localized: "Your acute workload is running below your chronic baseline.")
        case .sustainable:
            return String(localized: "Your workload is within your sustainable range.")
        case .intermediate:
            return nil
        }
    }

    // MARK: - S1 Deep sleep debt

    static func deepSleepDebtBadge(for result: DeepSleepDebtResult) -> StatusBadge {
        StatusBadge(text: String(localized: "Deficit"), tint: .warn)
    }

    static func deepSleepDebtTakeaway(for result: DeepSleepDebtResult) -> String {
        String(
            format: NSLocalizedString(
                "Deep sleep is running %d min below your baseline.",
                comment: "Deep sleep debt takeaway"
            ),
            Int(result.deficitMinutes)
        )
    }

    static func deepSleepDebtInsightMessage(for result: DeepSleepDebtResult) -> String {
        String(
            format: NSLocalizedString(
                "Your 7-night deep sleep average is %d min — %d min below your baseline of %d min.",
                comment: "Deep sleep debt insight message"
            ),
            Int(result.averageDeepMinutes),
            Int(result.deficitMinutes),
            Int(result.baselineDeepMinutes)
        )
    }

    // MARK: - S2 Sleep and performance

    static func sleepPerformanceBadge(for result: SleepPerformanceResult) -> StatusBadge {
        StatusBadge(text: String(localized: "Positive"), tint: .good)
    }

    static func sleepPerformanceTakeaway(for result: SleepPerformanceResult) -> String {
        String(
            format: NSLocalizedString(
                "Nights with better sleep paired with higher workloads (r = %.2f).",
                comment: "Sleep and performance takeaway"
            ),
            result.pearson
        )
    }

    // MARK: - S3 REM trend

    static func remTrendBadge(for result: RemTrendResult) -> StatusBadge {
        StatusBadge(text: String(localized: "Drop"), tint: .warn)
    }

    static func remTrendTakeaway(for result: RemTrendResult) -> String {
        String(
            format: NSLocalizedString(
                "Last night's REM share is %d pts below your 30-night baseline.",
                comment: "REM trend takeaway"
            ),
            Int(result.dropPoints)
        )
    }

    static func remTrendInsightMessage(for result: RemTrendResult) -> String {
        String(
            format: NSLocalizedString(
                "Your REM share has dropped %d percentage points below your 30-night baseline of %d%%.",
                comment: "REM trend insight message"
            ),
            Int(result.dropPoints),
            Int(result.baselineRemPercent)
        )
    }

    // MARK: - S4 Sleep regularity

    static func sleepRegularityBadge(for result: SleepRegularityResult) -> StatusBadge {
        StatusBadge(text: String(localized: "Irregular"), tint: .warn)
    }

    static func sleepRegularityTakeaway(for result: SleepRegularityResult) -> String {
        String(
            format: NSLocalizedString(
                "Your bedtime varied by about %d min across the last %d nights.",
                comment: "Sleep regularity takeaway"
            ),
            Int(result.startTimeStdDevMinutes),
            result.nightCount
        )
    }

    // MARK: - A2 Intensity distribution

    /// The intensity badge follows the insight's own firing rule: a
    /// vigorous share above 40 % reads high, below 15 % reads low.
    static func intensityBadge(for result: IntensityResult) -> StatusBadge {
        if result.vigorousPercent > 40 {
            return StatusBadge(text: String(localized: "High"), tint: .warn)
        }
        if result.vigorousPercent < 15 {
            return StatusBadge(text: String(localized: "Low"), tint: .info)
        }
        return StatusBadge(text: String(localized: "Balanced"), tint: .good)
    }

    static func intensityTakeaway(for result: IntensityResult) -> String {
        String(
            format: NSLocalizedString(
                "Vigorous minutes made up %d%% of your weekly movement.",
                comment: "Intensity distribution takeaway"
            ),
            Int(result.vigorousPercent)
        )
    }

    static func intensityInsightMessage(for result: IntensityResult) -> String {
        String(
            format: NSLocalizedString(
                "You logged %d moderate and %d vigorous minutes this week.",
                comment: "Intensity distribution insight message"
            ),
            Int(result.totalModerateMinutes),
            Int(result.totalVigorousMinutes)
        )
    }

    // MARK: - A3 Recovery gap

    static func recoveryGapBadge(for result: RecoveryGapResult) -> StatusBadge {
        StatusBadge(text: String(localized: "Suppressed"), tint: .warn)
    }

    static func recoveryGapTakeaway(for result: RecoveryGapResult) -> String {
        String(
            format: NSLocalizedString(
                "Your nocturnal HRV stayed below your baseline on %d of the last 7 nights.",
                comment: "Recovery gap takeaway"
            ),
            result.suppressedNights
        )
    }

    static func recoveryGapInsightMessage(for result: RecoveryGapResult) -> String {
        String(
            format: NSLocalizedString(
                "Your nightly HRV median ran below your %d ms baseline on %d of the last 7 nights.",
                comment: "Recovery gap insight message"
            ),
            Int(result.baselineHrv),
            result.suppressedNights
        )
    }

    // MARK: - A4 Consistency

    static func consistencyBadge(for result: ConsistencyResult) -> StatusBadge {
        StatusBadge(text: String(localized: "Variable"), tint: .info)
    }

    static func consistencyTakeaway(for result: ConsistencyResult) -> String {
        String(
            localized: "Your step count is steady while your vigorous minutes vary from day to day."
        )
    }

    // MARK: - A5 Weekly structure

    static func weeklyStructureBadge(for result: WeeklyStructureResult) -> StatusBadge {
        StatusBadge(text: String(localized: "Review"), tint: .info)
    }

    static func weeklyStructureTakeaway(for result: WeeklyStructureResult) -> String {
        String(
            format: NSLocalizedString(
                "%d training days and %d rest days this week.",
                comment: "Weekly structure takeaway"
            ),
            result.trainingDays,
            result.restDays
        )
    }
}
