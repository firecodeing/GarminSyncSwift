import Foundation

// sourcery: AutoMockable
@MainActor
protocol HealthInsightsUseCaseProtocol {
    func execute(deviceId: String, now: Date) async -> InsightsSnapshot
}

@MainActor
struct HealthInsights: HealthInsightsUseCaseProtocol {
    private let repository: any HealthStatsRepository

    init(repository: any HealthStatsRepository) {
        self.repository = repository
    }

    func execute(deviceId: String, now: Date) async -> InsightsSnapshot {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        // 30-day baseline window plus the 7-day comparison window.
        let fetchSince = calendar.date(byAdding: .day, value: -InsightComputer.fetchDaysBack, to: today)
            ?? today

        let sessions = await repository.sleepSessionTotals(deviceId: deviceId, since: fetchSince)
            .filter { $0.startDate >= fetchSince }
            .sorted { $0.startDate < $1.startDate }
        let hrvPoints = await repository.hrvPoints(deviceId: deviceId, since: fetchSince)
            .filter { $0.timestamp >= fetchSince }
            .sorted { $0.timestamp < $1.timestamp }
        let heartRates = await repository.heartRateHistory(deviceId: deviceId, since: fetchSince)
            .filter { $0.timestamp >= fetchSince }
            .sorted { $0.timestamp < $1.timestamp }
        let activity = await repository.dailyActivityTotals(deviceId: deviceId, since: fetchSince)
            .filter { $0.date >= fetchSince }
            .sorted { $0.date < $1.date }

        let computer = InsightComputer(
            calendar: calendar,
            today: today,
            sessions: sessions,
            hrvPoints: hrvPoints,
            heartRates: heartRates,
            activity: activity
        )
        let baselineDays = computer.baselineDaysWithData
        let baselineComplete = baselineDays >= InsightComputer.baselineCompleteDays
        let trainingLoad = computer.trainingLoad()
        return InsightsSnapshot(
            readiness: computer.readiness(baselineComplete: baselineComplete, trainingLoad: trainingLoad),
            baselineDays: baselineDays,
            baselineTargetDays: InsightComputer.baselineCompleteDays,
            baselineComplete: baselineComplete,
            deepSleepDebt: computer.deepSleepDebt(),
            sleepPerformance: computer.sleepPerformance(),
            remTrend: computer.remTrend(),
            sleepRegularity: computer.sleepRegularity(),
            trainingLoad: trainingLoad,
            intensityDistribution: computer.intensityDistribution(),
            recoveryGap: computer.recoveryGap(),
            consistency: computer.consistency(),
            weeklyStructure: computer.weeklyStructure(),
            deepSleepNights: computer.deepSleepNights,
            remNights: computer.remNights,
            workloadDays: computer.workloadDays,
            intensityDays: computer.intensityDays,
            nocturnalHrv: computer.nocturnalHrv
        )
    }
}

/// Pure computation over the fetched on-device data. All insight rules live
/// here so the use case only fetches and assembles the snapshot.
private struct InsightComputer {
    /// Days fetched back from today: the 30-night baseline plus the
    /// 7-night comparison window.
    static let fetchDaysBack = 36
    /// Minimum data points required for a 30-day baseline median.
    static let minBaselinePoints = 7
    /// Days with both a sleep session and an activity total required for a
    /// complete baseline (and thus for the readiness score).
    static let baselineCompleteDays = 14

    let calendar: Calendar
    let today: Date
    let sessions: [SleepSessionTotal]
    let hrvPoints: [HrvPoint]
    let heartRates: [HeartRatePoint]
    let activity: [DailyActivityTotal]

    // MARK: - Night and day attribution

    /// Nights keyed by the calendar day of the session start; when several
    /// sessions share a night, the latest-starting one wins.
    private var nights: [Date: SleepSessionTotal] {
        var result: [Date: SleepSessionTotal] = [:]
        for session in sessions {
            result[calendar.startOfDay(for: session.startDate)] = session
        }
        return result
    }

    /// Activity totals keyed by calendar day.
    private var activityByDay: [Date: DailyActivityTotal] {
        var result: [Date: DailyActivityTotal] = [:]
        for total in activity {
            result[calendar.startOfDay(for: total.date)] = total
        }
        return result
    }

    /// The nocturnal window a timestamp belongs to: samples from 22:00 to
    /// 06:00 belong to the night that began the previous evening. Returns
    /// the night's calendar day, or nil outside the window.
    private func nocturnalNight(of timestamp: Date) -> Date? {
        let components = calendar.dateComponents([.hour], from: timestamp)
        guard let hour = components.hour else { return nil }
        let day = calendar.startOfDay(for: timestamp)
        if hour >= 22 { return day }
        if hour < 6 { return calendar.date(byAdding: .day, value: -1, to: day) }
        return nil
    }

    /// Median nocturnal HRV per night.
    private var nightlyHrv: [Date: Double] {
        var samplesByNight: [Date: [Double]] = [:]
        for point in hrvPoints {
            guard let night = nocturnalNight(of: point.timestamp) else { continue }
            samplesByNight[night, default: []].append(point.value)
        }
        return samplesByNight.mapValues { Self.median($0) ?? 0 }
    }

    /// Lowest 30-minute rolling average of overnight heart rate per night.
    /// Requires at least two samples in the nocturnal window.
    private var nightlyRhr: [Date: Double] {
        var samplesByNight: [Date: [HeartRatePoint]] = [:]
        for point in heartRates {
            guard let night = nocturnalNight(of: point.timestamp) else { continue }
            samplesByNight[night, default: []].append(point)
        }
        var result: [Date: Double] = [:]
        for (night, samples) in samplesByNight where samples.count >= 2 {
            let sorted = samples.sorted { $0.timestamp < $1.timestamp }
            var lowest = Double.infinity
            for index in sorted.indices {
                let start = sorted[index].timestamp
                let windowEnd = start.addingTimeInterval(30 * 60)
                let window = sorted[index...].prefix { $0.timestamp < windowEnd }
                let average = window.reduce(0) { $0 + Double($1.heartRate) } / Double(window.count)
                lowest = min(lowest, average)
            }
            result[night] = lowest
        }
        return result
    }

    // MARK: - Windows and statistics

    /// The `count` trailing calendar days ending today, oldest first.
    private func trailingDays(_ count: Int) -> [Date] {
        (0..<count).map { offset in
            calendar.date(byAdding: .day, value: offset - (count - 1), to: today) ?? today
        }
    }

    /// The `count` calendar days preceding `day`.
    private func precedingDays(_ count: Int, before day: Date) -> [Date] {
        (1...count).map { offset in
            calendar.date(byAdding: .day, value: -offset, to: day) ?? day
        }
    }

    /// The 30-day baseline window preceding the 7-day comparison window.
    private var baselineWindow: [Date] {
        Array(trailingDays(Self.fetchDaysBack + 1).dropLast(7))
    }

    /// Median of the values available on the given days, requiring at least
    /// `minPoints` days with data.
    private func baselineMedian(
        _ days: [Date],
        minPoints: Int = Self.minBaselinePoints,
        values: (Date) -> Double?
    ) -> Double? {
        let collected = days.compactMap(values)
        guard collected.count >= minPoints else { return nil }
        return Self.median(collected)
    }

    static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        if sorted.count.isMultiple(of: 2) {
            return (sorted[middle - 1] + sorted[middle]) / 2
        }
        return sorted[middle]
    }

    static func mean(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    /// Population standard deviation.
    static func standardDeviation(_ values: [Double]) -> Double? {
        guard let mean = mean(values) else { return nil }
        let variance = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count)
        return sqrt(variance)
    }

    /// Coefficient of variation (population std dev / mean), nil when the
    /// mean is not positive.
    static func coefficientOfVariation(_ values: [Double]) -> Double? {
        guard
            let mean = mean(values), mean > 0,
            let stdDev = standardDeviation(values) else { return nil }
        return stdDev / mean
    }

    /// Pearson correlation coefficient, or nil when either series has no
    /// variance.
    static func pearson(_ xs: [Double], _ ys: [Double]) -> Double? {
        guard xs.count == ys.count, xs.count >= 2 else { return nil }
        guard let meanX = mean(xs), let meanY = mean(ys) else { return nil }
        var numerator = 0.0
        var sumXSquared = 0.0
        var sumYSquared = 0.0
        for (x, y) in zip(xs, ys) {
            numerator += (x - meanX) * (y - meanY)
            sumXSquared += (x - meanX) * (x - meanX)
            sumYSquared += (y - meanY) * (y - meanY)
        }
        guard sumXSquared > 0, sumYSquared > 0 else { return nil }
        return numerator / sqrt(sumXSquared * sumYSquared)
    }

    static func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
        min(max(value, low), high)
    }

    /// Maps a nightly-vs-baseline ratio to a 0–100 sub-score around 50:
    /// a ±50% deviation maps to 0/100, clamped.
    static func ratioSubScore(_ ratio: Double) -> Double {
        clamp(50 + 200 * (ratio - 1), 0, 100)
    }

    // MARK: - Shared quantities

    /// Workload of a day: moderate minutes plus twice the vigorous minutes.
    /// Nil when the day has no minute data at all.
    private func workload(of total: DailyActivityTotal) -> Double? {
        guard total.moderateMinutes != nil || total.vigorousMinutes != nil else { return nil }
        return Double(total.moderateMinutes ?? 0) + 2 * Double(total.vigorousMinutes ?? 0)
    }

    /// Hard-training day: vigorous minutes above 30 or active calories
    /// above 500.
    private func isHardDay(_ total: DailyActivityTotal) -> Bool {
        (total.vigorousMinutes ?? 0) > 30 || (total.activeCalories ?? 0) > 500
    }

    /// Trailing days (max 30) having both a sleep session and an activity
    /// total; the baseline progress numerator.
    var baselineDaysWithData: Int {
        trailingDays(30).filter { day in
            nights[day] != nil && activityByDay[day] != nil
        }.count
    }

    /// Suppressed nights in the trailing 7 days: nocturnal HRV median more
    /// than 10% below the 30-night baseline median, falling 24–48h (one to
    /// two calendar days) after a hard-training day.
    private func suppressedNights(baselineHrv: Double) -> [Date] {
        trailingDays(7).filter { night in
            guard let hrv = nightlyHrv[night], hrv < baselineHrv * 0.9 else { return false }
            for offset in 1...2 {
                guard
                    let hardDay = calendar.date(byAdding: .day, value: -offset, to: night),
                    let total = activityByDay[hardDay], isHardDay(total) else { continue }
                return true
            }
            return false
        }
    }

    // MARK: - Insights

    /// S1 Deep Sleep Debt: the 7-night average deep minutes at least 45 min
    /// below the 30-night baseline median.
    func deepSleepDebt() -> DeepSleepDebtResult? {
        let windowNights = trailingDays(7).compactMap { nights[$0] }
        guard windowNights.count >= 5 else { return nil }
        guard let average = Self.mean(windowNights.map(\.deepMinutes)) else { return nil }
        guard let baseline = baselineMedian(baselineWindow, values: { nights[$0]?.deepMinutes }) else {
            return nil
        }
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
    func sleepPerformance() -> SleepPerformanceResult? {
        var qualities: [Double] = []
        var workloads: [Double] = []
        for day in trailingDays(30) {
            guard let session = nights[day] else { continue }
            let quality = session.deepMinutes + 0.5 * session.remMinutes
            guard
                let nextDay = calendar.date(byAdding: .day, value: 1, to: day),
                let total = activityByDay[nextDay],
                let dayWorkload = workload(of: total) else { continue }
            qualities.append(quality)
            workloads.append(dayWorkload)
        }
        guard qualities.count >= 14 else { return nil }
        guard let pearson = Self.pearson(qualities, workloads) else { return nil }
        guard pearson >= 0.5 else { return nil }
        return SleepPerformanceResult(pearson: pearson, pairCount: qualities.count)
    }

    /// S3 REM Trend: last night's REM share at least 5 percentage points
    /// below the 30-night baseline median.
    func remTrend() -> RemTrendResult? {
        guard
            let lastNight = nights.keys.max(), let session = nights[lastNight],
            let lastRem = session.remPercent else { return nil }
        guard let baseline = baselineMedian(
            precedingDays(30, before: lastNight),
            values: { nights[$0]?.remPercent }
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
    func sleepRegularity() -> SleepRegularityResult? {
        let windowNights = trailingDays(14).compactMap { nights[$0] }
        guard windowNights.count >= 10 else { return nil }
        let startMinutes = windowNights.map { session -> Double in
            let components = calendar.dateComponents([.hour, .minute], from: session.startDate)
            return Double(components.hour ?? 0) * 60 + Double(components.minute ?? 0)
        }
        guard let stdDev = Self.standardDeviation(startMinutes) else { return nil }
        guard stdDev >= 90 else { return nil }
        return SleepRegularityResult(startTimeStdDevMinutes: stdDev, nightCount: windowNights.count)
    }

    /// A1 Training Load (ACWR): mean workload of the trailing 7 days over
    /// the mean workload of the trailing 28 days including the acute week.
    /// Present whenever computable; the band carries whether it fires.
    func trainingLoad() -> TrainingLoadResult? {
        let acuteWorkloads = trailingDays(7).compactMap { day -> Double? in
            guard let total = activityByDay[day] else { return nil }
            return workload(of: total)
        }
        let chronicWorkloads = trailingDays(28).compactMap { day -> Double? in
            guard let total = activityByDay[day] else { return nil }
            return workload(of: total)
        }
        guard acuteWorkloads.count >= 5, chronicWorkloads.count >= 21 else { return nil }
        guard
            let acute = Self.mean(acuteWorkloads), let chronic = Self.mean(chronicWorkloads),
            chronic > 0 else { return nil }
        let acwr = acute / chronic
        let band: AcwrBand
        if acwr > 1.5 {
            band = .high
        } else if acwr < 0.7 {
            band = .low
        } else if (0.8...1.3).contains(acwr) {
            band = .sustainable
        } else {
            band = .intermediate
        }
        return TrainingLoadResult(acwr: acwr, acuteLoad: acute, chronicLoad: chronic, band: band)
    }

    /// A2 Intensity Distribution: vigorous share of weekly minutes below 15%
    /// or above 40%.
    func intensityDistribution() -> IntensityResult? {
        let daysWithMinutes = trailingDays(7).compactMap { activityByDay[$0] }.filter {
            $0.moderateMinutes != nil || $0.vigorousMinutes != nil
        }
        guard daysWithMinutes.count >= 4 else { return nil }
        let totalModerate = daysWithMinutes.reduce(0) { $0 + Double($1.moderateMinutes ?? 0) }
        let totalVigorous = daysWithMinutes.reduce(0) { $0 + Double($1.vigorousMinutes ?? 0) }
        let total = totalModerate + totalVigorous
        guard total > 0 else { return nil }
        let percent = totalVigorous / total * 100
        guard percent < 15 || percent > 40 else { return nil }
        return IntensityResult(
            vigorousPercent: percent,
            totalModerateMinutes: totalModerate,
            totalVigorousMinutes: totalVigorous
        )
    }

    /// A3 Recovery Gap: at least 3 suppressed nights within the trailing
    /// 7 days.
    func recoveryGap() -> RecoveryGapResult? {
        guard let baseline = baselineMedian(baselineWindow, values: { nightlyHrv[$0] }) else {
            return nil
        }
        let suppressed = suppressedNights(baselineHrv: baseline)
        guard suppressed.count >= 3 else { return nil }
        return RecoveryGapResult(suppressedNights: suppressed.count, baselineHrv: baseline)
    }

    /// A4 Consistency vs Intensity: over the trailing 14 days, steps CV
    /// below 0.20 and vigorous-minutes CV above 0.60.
    func consistency() -> ConsistencyResult? {
        let paired = trailingDays(14).compactMap { activityByDay[$0] }.filter {
            $0.steps != nil && $0.vigorousMinutes != nil
        }
        guard paired.count >= 10 else { return nil }
        let steps = paired.map { Double($0.steps ?? 0) }
        let vigorous = paired.map { Double($0.vigorousMinutes ?? 0) }
        guard
            let stepsCV = Self.coefficientOfVariation(steps),
            let vigorousCV = Self.coefficientOfVariation(vigorous) else { return nil }
        guard stepsCV < 0.20 && vigorousCV > 0.60 else { return nil }
        return ConsistencyResult(stepsCV: stepsCV, vigorousCV: vigorousCV)
    }

    /// A5 Weekly Structure: rest-day placement over the trailing 7 calendar
    /// days; fires with suggestions when the week is unbalanced.
    func weeklyStructure() -> WeeklyStructureResult? {
        let days = trailingDays(7)
        let workloads = days.compactMap { day -> (Date, Double)? in
            guard let total = activityByDay[day], let dayWorkload = workload(of: total) else {
                return nil
            }
            return (day, dayWorkload)
        }
        guard workloads.count >= 4 else { return nil }
        let trainingDays = workloads.filter { $0.1 > 0 }
        let restDays = workloads.filter { $0.1 == 0 }
        let allWorkloads = workloads.map(\.1)
        guard let medianWorkload = Self.median(allWorkloads) else { return nil }
        let longest = allWorkloads.max() ?? 0
        var suggestions: [WeeklySuggestion] = []
        if restDays.isEmpty {
            suggestions.append(.noRestDay)
        }
        if trainingDays.count >= 6 {
            suggestions.append(.tooManyTrainingDays)
        }
        if longest > 2 * medianWorkload {
            suggestions.append(.longestDayDominant)
        }
        if !restDays.isEmpty {
            let restIndices = restDays.compactMap { days.firstIndex(of: $0.0) }
            let allInFirstTwo = restIndices.allSatisfy { $0 <= 1 }
            let allInLastTwo = restIndices.allSatisfy { $0 >= 5 }
            if allInFirstTwo || allInLastTwo {
                suggestions.append(.clusteredRestDays)
            }
        }
        guard !suggestions.isEmpty else { return nil }
        return WeeklyStructureResult(
            trainingDays: trainingDays.count,
            restDays: restDays.count,
            longestDayWorkload: longest,
            medianDayWorkload: medianWorkload,
            suggestions: suggestions
        )
    }

    /// R1 Training Readiness Score: weighted 0–100 composite, computed only
    /// when all five components and the 14-day baseline are available.
    /// Weights: HRV 30%, RHR 20%, sleep 25%, load 15%, recovery 10%.
    func readiness(baselineComplete: Bool, trainingLoad: TrainingLoadResult?) -> ReadinessScore? {
        guard baselineComplete else { return nil }
        guard let hrvSub = hrvComponent() else { return nil }
        guard let rhrSub = rhrComponent() else { return nil }
        guard let sleepSub = sleepComponent() else { return nil }
        guard let load = trainingLoad else { return nil }
        let loadSub = Self.clamp(100 - 100 * abs(load.acwr - 1), 0, 100)
        guard let hrvBaseline = baselineMedian(baselineWindow, values: { nightlyHrv[$0] }) else {
            return nil
        }
        let suppressed = suppressedNights(baselineHrv: hrvBaseline).count
        let recoverySub = Self.clamp(100 - 25 * Double(suppressed), 0, 100)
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
        guard let lastNight = nightlyHrv.keys.max(), let nightly = nightlyHrv[lastNight] else {
            return nil
        }
        guard let baseline = baselineMedian(
            precedingDays(30, before: lastNight),
            values: { nightlyHrv[$0] }
        ), baseline > 0 else { return nil }
        return Self.ratioSubScore(nightly / baseline)
    }

    /// RHR component: last night's lowest 30-minute overnight average against
    /// the 30-night baseline median, inverted so lower is better.
    private func rhrComponent() -> Double? {
        guard let lastNight = nightlyRhr.keys.max(), let nightly = nightlyRhr[lastNight] else {
            return nil
        }
        guard let baseline = baselineMedian(
            precedingDays(30, before: lastNight),
            values: { nightlyRhr[$0] }
        ), baseline > 0 else { return nil }
        return Self.clamp(50 + 200 * (1 - nightly / baseline), 0, 100)
    }

    /// Sleep component: averages the deep-sleep and total-duration ratio
    /// sub-scores of last night.
    private func sleepComponent() -> Double? {
        guard let lastNight = nights.keys.max(), let session = nights[lastNight] else { return nil }
        let baselineDays = precedingDays(30, before: lastNight)
        guard
            let deepBaseline = baselineMedian(baselineDays, values: { nights[$0]?.deepMinutes }),
            let totalBaseline = baselineMedian(baselineDays, values: { nights[$0]?.totalMinutes }),
            deepBaseline > 0, totalBaseline > 0 else { return nil }
        let deepSub = Self.ratioSubScore(session.deepMinutes / deepBaseline)
        let totalSub = Self.ratioSubScore(session.totalMinutes / totalBaseline)
        return (deepSub + totalSub) / 2
    }

    // MARK: - Chart series

    /// Deep minutes of the 30 most recent nights, oldest first.
    var deepSleepNights: [ChartPoint] {
        nights.keys.sorted().suffix(30).compactMap { day in
            guard let session = nights[day] else { return nil }
            return ChartPoint(date: day, value: session.deepMinutes)
        }
    }

    /// REM share in percent of the 30 most recent nights, oldest first.
    var remNights: [ChartPoint] {
        nights.keys.sorted().suffix(30).compactMap { day in
            guard let session = nights[day], let percent = session.remPercent else { return nil }
            return ChartPoint(date: day, value: percent)
        }
    }

    /// Workload of the trailing 28 days that have activity data.
    var workloadDays: [ChartPoint] {
        trailingDays(28).compactMap { day in
            guard let total = activityByDay[day], let dayWorkload = workload(of: total) else {
                return nil
            }
            return ChartPoint(date: day, value: dayWorkload)
        }
    }

    /// Moderate and vigorous minutes of the trailing 7 days that have data.
    var intensityDays: [DailyIntensity] {
        trailingDays(7).compactMap { day in
            guard
                let total = activityByDay[day],
                total.moderateMinutes != nil || total.vigorousMinutes != nil else { return nil }
            return DailyIntensity(
                day: day,
                moderateMinutes: Double(total.moderateMinutes ?? 0),
                vigorousMinutes: Double(total.vigorousMinutes ?? 0)
            )
        }
    }

    /// Nocturnal HRV nightly medians of the trailing 30 nights, timestamped
    /// at the night's start (22:00).
    var nocturnalHrv: [ChartPoint] {
        trailingDays(30).compactMap { day in
            guard let value = nightlyHrv[day] else { return nil }
            let timestamp = calendar.date(byAdding: .hour, value: 22, to: day) ?? day
            return ChartPoint(date: timestamp, value: value)
        }
    }
}
