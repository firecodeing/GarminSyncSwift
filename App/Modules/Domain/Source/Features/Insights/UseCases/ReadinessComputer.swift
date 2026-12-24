import Foundation

/// Computes the Training Readiness Score (R1) and its component sub-scores
/// over `InsightData`. Pure computation — no fetching, no side effects.
public struct ReadinessComputer {
    public let data: InsightData

    /// R1 Training Readiness Score: weighted 0–100 composite, computed only
    /// when all five components and the 14-day baseline are available.
    /// Weights: HRV 30%, RHR 20%, sleep 25%, load 15%, recovery 10%.
    public func readiness(baselineComplete: Bool, trainingLoad: TrainingLoadResult?) -> ReadinessScore? {
        guard baselineComplete else { return nil }
        guard let hrvSub = hrvComponent() else { return nil }
        guard let rhrSub = rhrComponent() else { return nil }
        guard let sleepSub = sleepComponent() else { return nil }
        guard let load = trainingLoad else { return nil }
        let loadSub = InsightStatistics.clamp(100 - 100 * abs(load.acwr - 1), 0, 100)
        guard
            let hrvBaseline = InsightStatistics.baselineMedian(
                data.baselineWindow, values: { data.nightlyHrv[$0] }
            ) else { return nil }
        let suppressed = data.suppressedNights(baselineHrv: hrvBaseline).count
        let recoverySub = InsightStatistics.clamp(100 - 25 * Double(suppressed), 0, 100)
        let composite = 0.30 * hrvSub + 0.20 * rhrSub + 0.25 * sleepSub
            + 0.15 * loadSub + 0.10 * recoverySub
        return ReadinessScore(
            score: Int(composite.rounded()),
            hrvSubScore: Int(hrvSub.rounded()),
            rhrSubScore: Int(rhrSub.rounded()),
            sleepSubScore: Int(sleepSub.rounded()),
            loadSubScore: Int(loadSub.rounded()),
            recoverySubScore: Int(recoverySub.rounded())
        )
    }

    /// HRV component: last night's nocturnal HRV median against the 30-night
    /// baseline median, mapped around 50.
    private func hrvComponent() -> Double? {
        guard
            let lastNight = data.nightlyHrv.keys.max(),
            let nightly = data.nightlyHrv[lastNight] else { return nil }
        guard
            let baseline = InsightStatistics.baselineMedian(
                data.precedingDays(30, before: lastNight),
                values: { data.nightlyHrv[$0] }
            ), baseline > 0 else { return nil }
        return InsightStatistics.ratioSubScore(nightly / baseline)
    }

    /// RHR component: last night's lowest 30-minute overnight average against
    /// the 30-night baseline median, inverted so lower is better.
    private func rhrComponent() -> Double? {
        guard
            let lastNight = data.nightlyRhr.keys.max(),
            let nightly = data.nightlyRhr[lastNight] else { return nil }
        guard
            let baseline = InsightStatistics.baselineMedian(
                data.precedingDays(30, before: lastNight),
                values: { data.nightlyRhr[$0] }
            ), baseline > 0 else { return nil }
        return InsightStatistics.clamp(50 + 200 * (1 - nightly / baseline), 0, 100)
    }

    /// Sleep component: averages the deep-sleep and total-duration ratio
    /// sub-scores of last night.
    private func sleepComponent() -> Double? {
        guard
            let lastNight = data.nights.keys.max(),
            let session = data.nights[lastNight] else { return nil }
        let baselineDays = data.precedingDays(30, before: lastNight)
        guard
            let deepBaseline = InsightStatistics.baselineMedian(
                baselineDays, values: { data.nights[$0]?.deepMinutes }
            ),
            let totalBaseline = InsightStatistics.baselineMedian(
                baselineDays, values: { data.nights[$0]?.totalMinutes }
            ),
            deepBaseline > 0, totalBaseline > 0 else { return nil }
        let deepSub = InsightStatistics.ratioSubScore(session.deepMinutes / deepBaseline)
        let totalSub = InsightStatistics.ratioSubScore(session.totalMinutes / totalBaseline)
        return (deepSub + totalSub) / 2
    }
}
