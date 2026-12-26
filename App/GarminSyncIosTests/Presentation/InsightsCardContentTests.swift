import Foundation
import Testing
@testable import Domain
@testable import Presentation

/// Derivation tests for the shared insights card content (plan sections
/// 5.8–5.9 and 6, AC-D8): every badge, takeaway, insight message and
/// component row is a pure function of the insight result — the list
/// card and its detail page render the same strings from this one source.
struct InsightsCardContentTests {
    @Test
    func acwrCaveatIsKeptVerbatim() {
        #expect(
            InsightsCardContent.acwrCaveat
                == "ACWR is scientifically contested and is not an injury predictor."
        )
    }

    @Test
    func readinessBandBadgesMapBands() {
        #expect(InsightsCardContent.readinessBandBadge(for: .ready) == StatusBadge(text: "Ready", tint: .good))
        #expect(InsightsCardContent.readinessBandBadge(for: .moderate) == StatusBadge(text: "Moderate", tint: .info))
        #expect(InsightsCardContent.readinessBandBadge(for: .recover) == StatusBadge(text: "Recover", tint: .warn))
    }

    @Test
    func readinessTakeawayNamesStrongestComponent() {
        // Training load (100) beats HRV (90); recovery ties at 100 but
        // the fixed order keeps training load (strict greater-than).
        let score = makeScore(86, hrv: 90, sleep: 80, load: 100, recovery: 100)
        #expect(
            InsightsCardContent.readinessTakeaway(for: score)
                == "Training load is your strongest component."
        )
    }

    @Test
    func readinessTakeawayBreaksTiesByFixedOrder() {
        let score = makeScore(70)
        #expect(
            InsightsCardContent.readinessTakeaway(for: score)
                == "Sleep is your strongest component."
        )
    }

    @Test
    func readinessInsightMessageRestatesBand() {
        let ready = makeScore(86, hrv: 90, sleep: 80, load: 100, recovery: 100)
        let moderate = makeScore(70)
        let recover = makeScore(50)
        #expect(InsightsCardContent.readinessInsightMessage(for: ready) == "You are ready to train today.")
        #expect(
            InsightsCardContent.readinessInsightMessage(for: moderate)
                == "Moderate readiness — keep today's intensity manageable."
        )
        #expect(
            InsightsCardContent.readinessInsightMessage(for: recover)
                == "Recover today — prioritize sleep and easy movement."
        )
    }

    @Test
    func readinessComponentRowsCarryWeightsAndScores() {
        let score = makeScore(86, hrv: 90, rhr: 70, sleep: 80, load: 100, recovery: 60)
        #expect(
            InsightsCardContent.readinessComponentRows(for: score) == [
                .init(label: "HRV · 30% weight", value: "90 of 100"),
                .init(label: "Resting HR · 20% weight", value: "70 of 100"),
                .init(label: "Sleep · 25% weight", value: "80 of 100"),
                .init(label: "Load · 15% weight", value: "100 of 100"),
                // swiftformat keeps this literal's trailing comma (--commas always)
                // swiftlint:disable:next trailing_comma
                .init(label: "Recovery · 10% weight", value: "60 of 100"),
            ]
        )
    }

    @Test
    func trainingLoadBadgesMapBands() {
        let sustainable = TrainingLoadResult(acwr: 1.1, acuteLoad: 100, chronicLoad: 100, band: .sustainable)
        let intermediate = TrainingLoadResult(acwr: 1.3, acuteLoad: 100, chronicLoad: 80, band: .intermediate)
        let high = TrainingLoadResult(acwr: 1.8, acuteLoad: 180, chronicLoad: 100, band: .high)
        let low = TrainingLoadResult(acwr: 0.5, acuteLoad: 50, chronicLoad: 100, band: .low)
        #expect(InsightsCardContent.trainingLoadBadge(for: sustainable) == StatusBadge(
            text: "Sustainable",
            tint: .good
        ))
        #expect(InsightsCardContent.trainingLoadBadge(for: intermediate) == StatusBadge(
            text: "Intermediate",
            tint: .info
        ))
        #expect(InsightsCardContent.trainingLoadBadge(for: high) == StatusBadge(text: "High", tint: .warn))
        #expect(InsightsCardContent.trainingLoadBadge(for: low) == StatusBadge(text: "Low", tint: .warn))
    }

    @Test
    func trainingLoadTakeawayFollowsBand() {
        let sustainable = TrainingLoadResult(acwr: 1.1, acuteLoad: 100, chronicLoad: 100, band: .sustainable)
        let intermediate = TrainingLoadResult(acwr: 1.3, acuteLoad: 100, chronicLoad: 80, band: .intermediate)
        let high = TrainingLoadResult(acwr: 1.8, acuteLoad: 180, chronicLoad: 100, band: .high)
        let low = TrainingLoadResult(acwr: 0.5, acuteLoad: 50, chronicLoad: 100, band: .low)
        #expect(
            InsightsCardContent.trainingLoadTakeaway(for: high)
                == "Your acute workload is running above your chronic baseline."
        )
        #expect(
            InsightsCardContent.trainingLoadTakeaway(for: low)
                == "Your acute workload is running below your chronic baseline."
        )
        #expect(
            InsightsCardContent.trainingLoadTakeaway(for: sustainable)
                == "Your workload is within your sustainable range."
        )
        // The intermediate band states nothing honest: the line hides.
        #expect(InsightsCardContent.trainingLoadTakeaway(for: intermediate) == nil)
    }

    @Test
    func deepSleepDebtContentDerivesFromResult() {
        let result = DeepSleepDebtResult(averageDeepMinutes: 100, baselineDeepMinutes: 145, deficitMinutes: 45)
        #expect(InsightsCardContent.deepSleepDebtBadge(for: result) == StatusBadge(text: "Deficit", tint: .warn))
        #expect(
            InsightsCardContent.deepSleepDebtTakeaway(for: result)
                == "Deep sleep is running 45 min below your baseline."
        )
        #expect(
            InsightsCardContent.deepSleepDebtInsightMessage(for: result)
                == "Your 7-night deep sleep average is 100 min — 45 min below your baseline of 145 min."
        )
    }

    @Test
    func sleepPerformanceContentDerivesFromResult() {
        let result = SleepPerformanceResult(pearson: 0.4237, pairCount: 20)
        #expect(InsightsCardContent.sleepPerformanceBadge(for: result) == StatusBadge(text: "Positive", tint: .good))
        #expect(
            InsightsCardContent.sleepPerformanceTakeaway(for: result)
                == "Nights with better sleep paired with higher workloads (r = 0.42)."
        )
    }

    @Test
    func remTrendContentDerivesFromResult() {
        let result = RemTrendResult(lastRemPercent: 22.6, baselineRemPercent: 25, dropPoints: 2.4)
        #expect(InsightsCardContent.remTrendBadge(for: result) == StatusBadge(text: "Drop", tint: .warn))
        #expect(
            InsightsCardContent.remTrendTakeaway(for: result)
                == "Last night's REM share is 2 pts below your 30-night baseline."
        )
        #expect(
            InsightsCardContent.remTrendInsightMessage(for: result)
                == "Your REM share has dropped 2 percentage points below your 30-night baseline of 25%."
        )
    }

    @Test
    func sleepRegularityContentDerivesFromResult() {
        let result = SleepRegularityResult(startTimeStdDevMinutes: 35.7, nightCount: 20)
        #expect(InsightsCardContent.sleepRegularityBadge(for: result) == StatusBadge(text: "Irregular", tint: .warn))
        #expect(
            InsightsCardContent.sleepRegularityTakeaway(for: result)
                == "Your bedtime varied by about 35 min across the last 20 nights."
        )
    }

    @Test
    func intensityBadgeFollowsFiringRule() {
        let high = IntensityResult(vigorousPercent: 45, totalModerateMinutes: 100, totalVigorousMinutes: 80)
        let low = IntensityResult(vigorousPercent: 10, totalModerateMinutes: 100, totalVigorousMinutes: 10)
        // The firing rule is strictly outside 15...40: the edges read balanced.
        let edgeHigh = IntensityResult(vigorousPercent: 40, totalModerateMinutes: 100, totalVigorousMinutes: 60)
        let edgeLow = IntensityResult(vigorousPercent: 15, totalModerateMinutes: 100, totalVigorousMinutes: 20)
        #expect(InsightsCardContent.intensityBadge(for: high) == StatusBadge(text: "High", tint: .warn))
        #expect(InsightsCardContent.intensityBadge(for: low) == StatusBadge(text: "Low", tint: .info))
        #expect(InsightsCardContent.intensityBadge(for: edgeHigh) == StatusBadge(text: "Balanced", tint: .good))
        #expect(InsightsCardContent.intensityBadge(for: edgeLow) == StatusBadge(text: "Balanced", tint: .good))
    }

    @Test
    func intensityContentDerivesFromResult() {
        let result = IntensityResult(vigorousPercent: 18.9, totalModerateMinutes: 100, totalVigorousMinutes: 20)
        #expect(
            InsightsCardContent.intensityTakeaway(for: result)
                == "Vigorous minutes made up 18% of your weekly movement."
        )
        #expect(
            InsightsCardContent.intensityInsightMessage(for: result)
                == "You logged 100 moderate and 20 vigorous minutes this week."
        )
    }

    @Test
    func recoveryGapContentDerivesFromResult() {
        let result = RecoveryGapResult(suppressedNights: 3, baselineHrv: 45)
        #expect(InsightsCardContent.recoveryGapBadge(for: result) == StatusBadge(text: "Suppressed", tint: .warn))
        #expect(
            InsightsCardContent.recoveryGapTakeaway(for: result)
                == "Your nocturnal HRV stayed below your baseline on 3 of the last 7 nights."
        )
        #expect(
            InsightsCardContent.recoveryGapInsightMessage(for: result)
                == "Your nightly HRV median ran below your 45 ms baseline on 3 of the last 7 nights."
        )
    }

    @Test
    func consistencyContentDerivesFromResult() {
        let result = ConsistencyResult(stepsCV: 0.314, vigorousCV: 0.423)
        #expect(InsightsCardContent.consistencyBadge(for: result) == StatusBadge(text: "Variable", tint: .info))
        #expect(
            InsightsCardContent.consistencyTakeaway(for: result)
                == "Your step count is steady while your vigorous minutes vary from day to day."
        )
    }

    @Test
    func weeklyStructureContentDerivesFromResult() {
        let result = WeeklyStructureResult(
            trainingDays: 4, restDays: 3, longestDayWorkload: 90,
            medianDayWorkload: 60, suggestions: [.noRestDay]
        )
        #expect(InsightsCardContent.weeklyStructureBadge(for: result) == StatusBadge(text: "Review", tint: .info))
        #expect(
            InsightsCardContent.weeklyStructureTakeaway(for: result)
                == "4 training days and 3 rest days this week."
        )
    }

    private func makeScore(
        _ score: Int,
        hrv: Int = 70,
        rhr: Int = 70,
        sleep: Int = 70,
        load: Int = 70,
        recovery: Int = 70
    ) -> ReadinessScore {
        ReadinessScore(
            score: score, hrvSubScore: hrv, rhrSubScore: rhr,
            sleepSubScore: sleep, loadSubScore: load, recoverySubScore: recovery
        )
    }
}
