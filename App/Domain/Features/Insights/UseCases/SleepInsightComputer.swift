import Foundation

/// Computes the sleep insights (S1–S4) and the sleep chart series over
/// `InsightData`. Pure computation — no fetching, no side effects.
public struct SleepInsightComputer {
    public let data: InsightData

    /// S1 Deep Sleep Debt: the 7-night average deep minutes at least 45 min
    /// below the 30-night baseline median.
    public func deepSleepDebt() -> DeepSleepDebtResult? {
        let windowNights = data.trailingDays(7).compactMap { data.nights[$0] }
        guard windowNights.count >= 5 else { return nil }
        guard let average = InsightStatistics.mean(windowNights.map(\.deepMinutes)) else { return nil }
        guard
            let baseline = InsightStatistics.baselineMedian(
                data.baselineWindow, values: { data.nights[$0]?.deepMinutes }
            ) else { return nil }
        let deficit = baseline - average
        guard deficit >= 45 else { return nil }
        return DeepSleepDebtResult(
            averageDeepMinutes: average,
            baselineDeepMinutes: baseline,
            deficitMinutes: deficit
        )
    }

    /// S2 Sleep→Performance Correlation: Pearson r between nightly sleep
    /// quality (deep + 0.5×REM minutes) and next-day workload over the
    /// trailing 30 matched night/day pairs; fires at r ≥ 0.5 with at least
    /// 14 pairs.
    public func sleepPerformance() -> SleepPerformanceResult? {
        var qualities: [Double] = []
        var workloads: [Double] = []
        for day in data.trailingDays(30) {
            guard let session = data.nights[day] else { continue }
            let quality = session.deepMinutes + 0.5 * session.remMinutes
            guard
                let nextDay = data.calendar.date(byAdding: .day, value: 1, to: day),
                let total = data.activityByDay[nextDay],
                let dayWorkload = data.workload(of: total) else { continue }
            qualities.append(quality)
            workloads.append(dayWorkload)
        }
        guard qualities.count >= 14 else { return nil }
        guard let pearson = InsightStatistics.pearson(qualities, workloads) else { return nil }
        guard pearson >= 0.5 else { return nil }
        return SleepPerformanceResult(pearson: pearson, pairCount: qualities.count)
    }

    /// S3 REM Trend: last night's REM share at least 5 percentage points
    /// below the 30-night baseline median.
    public func remTrend() -> RemTrendResult? {
        guard
            let lastNight = data.nights.keys.max(), let session = data.nights[lastNight],
            let lastRem = session.remPercent else { return nil }
        guard
            let baseline = InsightStatistics.baselineMedian(
                data.precedingDays(30, before: lastNight),
                values: { data.nights[$0]?.remPercent }
            ) else { return nil }
        let drop = baseline - lastRem
        guard drop >= 5 else { return nil }
        return RemTrendResult(
            lastRemPercent: lastRem,
            baselineRemPercent: baseline,
            dropPoints: drop
        )
    }

    /// S4 Sleep Regularity: population std dev of sleep start times over the
    /// trailing 14 nights at least 90 minutes.
    public func sleepRegularity() -> SleepRegularityResult? {
        let windowNights = data.trailingDays(14).compactMap { data.nights[$0] }
        guard windowNights.count >= 10 else { return nil }
        let startMinutes = windowNights.map { session -> Double in
            let components = data.calendar.dateComponents([.hour, .minute], from: session.startDate)
            return Double(components.hour ?? 0) * 60 + Double(components.minute ?? 0)
        }
        guard let stdDev = InsightStatistics.standardDeviation(startMinutes) else { return nil }
        guard stdDev >= 90 else { return nil }
        return SleepRegularityResult(startTimeStdDevMinutes: stdDev, nightCount: windowNights.count)
    }

    // MARK: - Chart series

    /// Deep minutes of the 30 most recent nights, oldest first.
    public var deepSleepNights: [ChartPoint] {
        data.nights.keys.sorted().suffix(30).compactMap { day in
            guard let session = data.nights[day] else { return nil }
            return ChartPoint(date: day, value: session.deepMinutes)
        }
    }

    /// REM share in percent of the 30 most recent nights, oldest first.
    public var remNights: [ChartPoint] {
        data.nights.keys.sorted().suffix(30).compactMap { day in
            guard let session = data.nights[day], let percent = session.remPercent else { return nil }
            return ChartPoint(date: day, value: percent)
        }
    }
}
