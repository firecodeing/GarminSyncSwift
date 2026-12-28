import Foundation
import Testing
@testable import Domain

struct HealthInsightsTests {
    private let calendar = Calendar.current

    /// Fixed "now": noon on an arbitrary day, so all day windows are
    /// deterministic.
    private var now: Date {
        let day = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))
        return calendar.date(byAdding: .hour, value: 12, to: day) ?? day
    }

    // MARK: - Fixture helpers

    private func day(_ offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)) ?? now
    }

    private func date(offset: Int, hour: Int, minute: Int = 0) -> Date {
        var components = calendar.dateComponents([.year, .month, .day], from: day(offset))
        components.hour = hour
        components.minute = minute
        return calendar.date(from: components) ?? day(offset)
    }

    /// A sleep session starting at `hour` on day `offset`; the session is
    /// attributed to that day's night.
    private func session(
        _ offset: Int,
        hour: Int = 23,
        minute: Int = 0,
        deep: Double,
        light: Double,
        rem: Double,
        awake: Double = 0
    ) -> SleepSessionTotal {
        SleepSessionTotal(
            startDate: date(offset: offset, hour: hour, minute: minute),
            // The session spans time-to-bed to wake-up: 8 hours after the
            // recorded start, as the parsed FIT sessions do.
            endDate: date(offset: offset, hour: hour, minute: minute).addingTimeInterval(8 * 3_600),
            deepMinutes: deep,
            lightMinutes: light,
            remMinutes: rem,
            awakeMinutes: awake
        )
    }

    /// Watch HRV summary for the night of day `offset`: dated the morning
    /// of the following day, after the session's wake time (as the watch's
    /// FIT timestamp is).
    private func hrvSummary(_ offset: Int, value: Double?) -> HrvSummaryPoint {
        HrvSummaryPoint(date: date(offset: offset + 1, hour: 8), lastNightAverage: value)
    }

    /// Watch resting heart-rate entry for the night of day `offset`: dated
    /// the morning of the following day.
    private func rhrEntry(
        _ offset: Int,
        restingHeartRate: Int?,
        currentDayRestingHeartRate: Int? = nil
    ) -> MyDayStatsSnapshot.RestingHeartRateEntry {
        rhrEntryAt(
            date(offset: offset + 1, hour: 8),
            restingHeartRate: restingHeartRate,
            currentDayRestingHeartRate: currentDayRestingHeartRate
        )
    }

    private func rhrEntryAt(
        _ date: Date,
        restingHeartRate: Int?,
        currentDayRestingHeartRate: Int? = nil
    ) -> MyDayStatsSnapshot.RestingHeartRateEntry {
        MyDayStatsSnapshot.RestingHeartRateEntry(
            date: date,
            restingHeartRate: restingHeartRate,
            currentDayRestingHeartRate: currentDayRestingHeartRate
        )
    }

    private func activityDay(
        _ offset: Int,
        moderate: Int? = nil,
        vigorous: Int? = nil,
        steps: Int? = nil,
        activeCalories: Int? = nil
    ) -> DailyActivityTotal {
        DailyActivityTotal(
            date: day(offset),
            steps: steps,
            calories: nil,
            activeCalories: activeCalories.map { Double($0) },
            moderateMinutes: moderate,
            vigorousMinutes: vigorous
        )
    }

    /// Direct `InsightData` construction for attribution tests.
    private func makeData(
        sessions: [SleepSessionTotal] = [],
        watchHrvSummaries: [HrvSummaryPoint] = [],
        watchRestingHeartRates: [MyDayStatsSnapshot.RestingHeartRateEntry] = [],
        activity: [DailyActivityTotal] = []
    ) -> InsightData {
        InsightData(
            calendar: calendar,
            today: calendar.startOfDay(for: now),
            sessions: sessions,
            watchHrvSummaries: watchHrvSummaries,
            watchRestingHeartRates: watchRestingHeartRates,
            activity: activity
        )
    }

    private func makeRepository(
        sessions: [SleepSessionTotal] = [],
        watchHrvSummaries: [HrvSummaryPoint] = [],
        watchRestingHeartRates: [MyDayStatsSnapshot.RestingHeartRateEntry] = [],
        activity: [DailyActivityTotal] = []
    ) -> HealthStatsRepositoryMock {
        let repository = HealthStatsRepositoryMock()
        repository.sleepSessionTotalsDeviceIdStringSinceDateSleepSessionTotalReturnValue = sessions
        repository.hrvSummaryEntriesDeviceIdStringSinceDateHrvSummaryPointReturnValue = watchHrvSummaries
        repository.restingHeartRateEntriesDeviceIdStringSinceDateMyDayStatsSnapshotRestingHeartRateEntryReturnValue =
            watchRestingHeartRates
        repository.dailyActivityTotalsDeviceIdStringSinceDateDailyActivityTotalReturnValue = activity
        return repository
    }

    private func execute(
        sessions: [SleepSessionTotal] = [],
        watchHrvSummaries: [HrvSummaryPoint] = [],
        watchRestingHeartRates: [MyDayStatsSnapshot.RestingHeartRateEntry] = [],
        activity: [DailyActivityTotal] = []
    ) async -> InsightsSnapshot {
        let repository = makeRepository(
            sessions: sessions,
            watchHrvSummaries: watchHrvSummaries,
            watchRestingHeartRates: watchRestingHeartRates,
            activity: activity
        )
        return await HealthInsights(repository: repository).execute(deviceId: "device-1", now: now)
    }

    /// 30 baseline nights (offsets -36..-7) with the given stage minutes.
    private func baselineNights(deep: Double = 100, light: Double = 300, rem: Double = 100)
        -> [SleepSessionTotal]
    {
        stride(from: -36, through: -7, by: 1).map { session($0, deep: deep, light: light, rem: rem) }
    }

    // MARK: - Watch-entry night attribution

    @Test
    func watchEntryDatedInsideSessionWindowAttributesToEveningNight() {
        // Entry dated 02:00 on day 0, inside the session window (22:00 on
        // day -1 to 06:00 on day 0): attributes to the evening-keyed night.
        let data = makeData(
            sessions: [session(-1, hour: 22, deep: 100, light: 300, rem: 100)],
            watchHrvSummaries: [HrvSummaryPoint(date: date(offset: 0, hour: 2), lastNightAverage: 80)]
        )

        #expect(data.nightlyHrv == [day(-1): 80])
    }

    @Test
    func watchEntryDatedAfterWakeAttributesToEveningNight() {
        // Fixture case: the watch summary is dated after the recorded wake
        // time; day-level attribution still maps it to the evening night.
        let data = makeData(
            sessions: [session(-1, hour: 22, deep: 100, light: 300, rem: 100)],
            watchHrvSummaries: [hrvSummary(-1, value: 80)],
            watchRestingHeartRates: [rhrEntry(-1, restingHeartRate: 50)]
        )

        #expect(data.nightlyHrv == [day(-1): 80])
        #expect(data.nightlyRhr == [day(-1): 50])
    }

    @Test
    func postMidnightSessionAttributesToItsStartDayNight() {
        // A session started 00:30 on day 0 with its entry dated that
        // morning attributes to the night keyed day 0 (the start day).
        let data = makeData(
            sessions: [session(0, hour: 0, minute: 30, deep: 100, light: 300, rem: 100)],
            watchHrvSummaries: [HrvSummaryPoint(date: date(offset: 0, hour: 8), lastNightAverage: 80)]
        )

        #expect(data.nightlyHrv == [day(0): 80])
    }

    @Test
    func watchEntryWithoutSessionYieldsNoValue() {
        let data = makeData(
            watchHrvSummaries: [hrvSummary(-1, value: 80)],
            watchRestingHeartRates: [rhrEntry(-1, restingHeartRate: 50)]
        )

        #expect(data.nightlyHrv.isEmpty)
        #expect(data.nightlyRhr.isEmpty)
    }

    @Test
    func watchEntryWithSessionWithoutEndDateYieldsNoValue() {
        // Sessions without an end date never qualify for attribution.
        let sessionWithoutEnd = SleepSessionTotal(
            startDate: date(offset: -1, hour: 22),
            endDate: nil,
            deepMinutes: 100,
            lightMinutes: 300,
            remMinutes: 100
        )
        let data = makeData(
            sessions: [sessionWithoutEnd],
            watchHrvSummaries: [hrvSummary(-1, value: 80)],
            watchRestingHeartRates: [rhrEntry(-1, restingHeartRate: 50)]
        )

        #expect(data.nightlyHrv.isEmpty)
        #expect(data.nightlyRhr.isEmpty)
    }

    @Test
    func watchEntryWithNilValueYieldsNoNightlyValue() {
        let data = makeData(
            sessions: [session(-1, hour: 22, deep: 100, light: 300, rem: 100)],
            watchHrvSummaries: [hrvSummary(-1, value: nil)],
            watchRestingHeartRates: [rhrEntry(-1, restingHeartRate: nil)]
        )

        #expect(data.nightlyHrv.isEmpty)
        #expect(data.nightlyRhr.isEmpty)
    }

    @Test
    func currentDayRestingHeartRateAloneYieldsNoNightlyRhr() {
        let data = makeData(
            sessions: [session(-1, hour: 22, deep: 100, light: 300, rem: 100)],
            watchRestingHeartRates: [
                rhrEntry(-1, restingHeartRate: nil, currentDayRestingHeartRate: 62),
            ]
        )

        #expect(data.nightlyRhr.isEmpty)
    }

    @Test
    func latestValueCarryingEntryWinsForOneNight() {
        // Two entries attributed to the same night: the later one carrying
        // a value wins (inputs ascend by date).
        let data = makeData(
            sessions: [session(-1, hour: 22, deep: 100, light: 300, rem: 100)],
            watchHrvSummaries: [
                HrvSummaryPoint(date: date(offset: 0, hour: 6), lastNightAverage: 80),
                HrvSummaryPoint(date: date(offset: 0, hour: 9), lastNightAverage: 90),
            ],
            watchRestingHeartRates: [
                rhrEntryAt(date(offset: 0, hour: 6), restingHeartRate: 55),
                rhrEntryAt(date(offset: 0, hour: 9), restingHeartRate: 48),
            ]
        )

        #expect(data.nightlyHrv == [day(-1): 90])
        #expect(data.nightlyRhr == [day(-1): 48])
    }

    @Test
    func laterEntryWithoutValueKeepsEarlierValue() {
        // An entry without a value does not overwrite the earlier value.
        let data = makeData(
            sessions: [session(-1, hour: 22, deep: 100, light: 300, rem: 100)],
            watchHrvSummaries: [
                HrvSummaryPoint(date: date(offset: 0, hour: 6), lastNightAverage: 80),
                HrvSummaryPoint(date: date(offset: 0, hour: 9), lastNightAverage: nil),
            ]
        )

        #expect(data.nightlyHrv == [day(-1): 80])
    }

    // MARK: - S1 Deep Sleep Debt

    @Test
    func deepSleepDebtFiresAt45MinuteDeficit() async throws {
        let snapshot = await execute(
            sessions: baselineNights() + (-6...0).map { session($0, deep: 55, light: 300, rem: 100) }
        )

        let result = try #require(snapshot.deepSleepDebt)
        #expect(result.deficitMinutes == 45)
        #expect(result.averageDeepMinutes == 55)
        #expect(result.baselineDeepMinutes == 100)
    }

    @Test
    func deepSleepDebtDoesNotFireAt44MinuteDeficit() async throws {
        let snapshot = await execute(
            sessions: baselineNights() + (-6...0).map { session($0, deep: 56, light: 300, rem: 100) }
        )

        #expect(snapshot.deepSleepDebt == nil)
    }

    @Test
    func deepSleepDebtFiresAt46MinuteDeficit() async throws {
        let snapshot = await execute(
            sessions: baselineNights() + (-6...0).map { session($0, deep: 54, light: 300, rem: 100) }
        )

        #expect(snapshot.deepSleepDebt?.deficitMinutes == 46)
    }

    @Test
    func deepSleepDebtRequiresFiveWindowNights() async throws {
        let snapshot = await execute(
            sessions: baselineNights() + (-3...0).map { session($0, deep: 50, light: 300, rem: 100) }
        )

        #expect(snapshot.deepSleepDebt == nil)
    }

    // MARK: - S2 Sleep to Performance Correlation

    /// Builds matched night/day pairs with quality pattern `xs` and
    /// workload pattern `ys` (repeated to `count` pairs).
    private func correlationPairs(xs: [Double], ys: [Double], count: Int)
        -> (sessions: [SleepSessionTotal], activity: [DailyActivityTotal])
    {
        var sessions: [SleepSessionTotal] = []
        var activity: [DailyActivityTotal] = []
        for index in 0..<count {
            let nightOffset = -(count - index)
            let quality = xs[index % xs.count]
            sessions.append(session(nightOffset, deep: quality, light: 0, rem: 0))
            let workload = ys[index % ys.count]
            activity.append(activityDay(nightOffset + 1, moderate: Int(workload), vigorous: 0))
        }
        return (sessions, activity)
    }

    @Test
    func sleepPerformanceFiresAtPearsonHalf() async throws {
        // xs = [0,1,2], ys = [0,2,1] repeated gives r = 0.5 exactly.
        let pairs = correlationPairs(xs: [0, 1, 2], ys: [0, 2, 1], count: 15)
        let snapshot = await execute(sessions: pairs.sessions, activity: pairs.activity)

        let result = try #require(snapshot.sleepPerformance)
        #expect(abs(result.pearson - 0.5) < 0.0001)
        #expect(result.pairCount == 15)
    }

    @Test
    func sleepPerformanceDoesNotFireBelowHalf() async throws {
        // Reversed pattern gives r = -1.
        let pairs = correlationPairs(xs: [0, 1, 2], ys: [2, 1, 0], count: 20)
        let snapshot = await execute(sessions: pairs.sessions, activity: pairs.activity)

        #expect(snapshot.sleepPerformance == nil)
    }

    @Test
    func sleepPerformanceRequiresFourteenPairs() async throws {
        let below = correlationPairs(xs: [0, 1, 2, 3], ys: [0, 1, 2, 3], count: 13)
        let snapshotBelow = await execute(sessions: below.sessions, activity: below.activity)
        #expect(snapshotBelow.sleepPerformance == nil)

        let enough = correlationPairs(xs: [0, 1, 2, 3], ys: [0, 1, 2, 3], count: 14)
        let snapshotEnough = await execute(sessions: enough.sessions, activity: enough.activity)
        #expect(snapshotEnough.sleepPerformance?.pairCount == 14)
    }

    // MARK: - S3 REM Trend

    /// Baseline nights at offsets -31..-2 with REM share 20%, plus a last
    /// night at offset -1 with the given REM share.
    private func remTrendData(lastRemPercent: Double) -> [SleepSessionTotal] {
        var sessions = stride(from: -31, through: -2, by: 1).map { offset in
            // deep 80, rem 20 -> total 100 -> REM share 20%.
            session(offset, deep: 80, light: 0, rem: 20)
        }
        let total = 100.0
        let rem = total * lastRemPercent / 100
        sessions.append(session(-1, deep: total - rem, light: 0, rem: rem))
        return sessions
    }

    @Test
    func remTrendFiresAt5PointDrop() async throws {
        let snapshot = await execute(sessions: remTrendData(lastRemPercent: 15))

        let result = try #require(snapshot.remTrend)
        #expect(abs(result.dropPoints - 5) < 0.0001)
    }

    @Test
    func remTrendDoesNotFireAt4PointDrop() async throws {
        let snapshot = await execute(sessions: remTrendData(lastRemPercent: 16))

        #expect(snapshot.remTrend == nil)
    }

    @Test
    func remTrendFiresAt6PointDrop() async throws {
        let snapshot = await execute(sessions: remTrendData(lastRemPercent: 14))

        let result = try #require(snapshot.remTrend)
        #expect(abs(result.dropPoints - 6) < 0.0001)
    }

    // MARK: - S4 Sleep Regularity

    /// 14 nights (offsets -13..0) alternating between two start times;
    /// the population std dev of start minutes is half the difference.
    private func regularityData(earlyHour: Int, earlyMinute: Int, lateHour: Int, lateMinute: Int)
        -> [SleepSessionTotal]
    {
        (-13...0).map { offset in
            if offset % 2 == 0 {
                return session(offset, hour: earlyHour, minute: earlyMinute, deep: 100, light: 300, rem: 100)
            }
            return session(offset, hour: lateHour, minute: lateMinute, deep: 100, light: 300, rem: 100)
        }
    }

    @Test
    func sleepRegularityFiresAt90MinuteStdDev() async throws {
        // 20:30 (1230 min) vs 23:30 (1410 min): std dev = 90.
        let snapshot = await execute(sessions: regularityData(
            earlyHour: 20,
            earlyMinute: 30,
            lateHour: 23,
            lateMinute: 30
        ))

        let result = try #require(snapshot.sleepRegularity)
        #expect(abs(result.startTimeStdDevMinutes - 90) < 0.0001)
        #expect(result.nightCount == 14)
    }

    @Test
    func sleepRegularityDoesNotFireAt89MinuteStdDev() async throws {
        // 20:31 (1231) vs 23:29 (1409): std dev = 89.
        let snapshot = await execute(sessions: regularityData(
            earlyHour: 20,
            earlyMinute: 31,
            lateHour: 23,
            lateMinute: 29
        ))

        #expect(snapshot.sleepRegularity == nil)
    }

    @Test
    func sleepRegularityFiresAt91MinuteStdDev() async throws {
        // 20:29 (1229) vs 23:31 (1411): std dev = 91.
        let snapshot = await execute(sessions: regularityData(
            earlyHour: 20,
            earlyMinute: 29,
            lateHour: 23,
            lateMinute: 31
        ))

        #expect(snapshot.sleepRegularity?.startTimeStdDevMinutes == 91)
    }

    // MARK: - A1 Training Load (ACWR)

    /// 21 chronic days (offsets -27..-7) with workload `chronic` and 7 acute
    /// days (offsets -6..0) with workload `acute`; ACWR = 4·acute/(3·chronic+acute).
    private func acwrData(chronic: Int, acute: Int) -> [DailyActivityTotal] {
        stride(from: -27, through: 0, by: 1).map { offset in
            let workload = offset >= -6 ? acute : chronic
            return activityDay(offset, moderate: workload, vigorous: 0)
        }
    }

    @Test
    func trainingLoadBands() async throws {
        let cases: [(chronic: Int, acute: Int, band: AcwrBand, acwr: Double)] = [
            (50, 50, .sustainable, 1.0),
            (25, 50, .high, 1.6),
            (85, 45, .low, 0.6),
            (50, 90, .intermediate, 1.5),
            (110, 70, .intermediate, 0.7),
            (80, 60, .sustainable, 0.8),
            (45, 65, .sustainable, 1.3),
        ]
        for testCase in cases {
            let snapshot = await execute(activity: acwrData(chronic: testCase.chronic, acute: testCase.acute))
            let result = try #require(snapshot.trainingLoad)
            #expect(result.band == testCase.band, "ACWR \(testCase.acwr) should be \(testCase.band)")
            #expect(abs(result.acwr - testCase.acwr) < 0.0001)
        }
    }

    @Test
    func trainingLoadRequiresMinimumCoverage() async throws {
        // 13 chronic days plus the 7 acute days: 20 days with data in the
        // 28-day chronic window, below the 21-day minimum.
        let activity = stride(from: -27, through: -15, by: 1).map {
            activityDay($0, moderate: 50, vigorous: 0)
        } + (-6...0).map { activityDay($0, moderate: 50, vigorous: 0) }
        let snapshot = await execute(activity: activity)

        #expect(snapshot.trainingLoad == nil)
    }

    @Test
    func trainingLoadCountsZeroMinuteDaysAsCoverage() async throws {
        // Rest days carry recorded zero minutes: they are minute data and
        // count toward the coverage minimum even though their workload is
        // zero, so a weekly pattern with two rest days per week stays
        // computable.
        let activity = stride(from: -27, through: 0, by: 1).map { offset in
            let residue = ((offset % 7) + 7) % 7
            return residue == 0 || residue == 4
                ? activityDay(offset, moderate: 0, vigorous: 0)
                : activityDay(offset, moderate: 50, vigorous: 0)
        }
        let snapshot = await execute(activity: activity)

        #expect(snapshot.trainingLoad != nil)
    }

    // MARK: - A2 Intensity Distribution

    @Test
    func intensityDistributionBoundaries() async throws {
        let cases: [(days: [(Int, Int)], fires: Bool, percent: Double)] = [
            ([(20, 4), (20, 4), (23, 3), (23, 3)], true, 14), // 14% fires
            ([(21, 4), (21, 4), (22, 3), (21, 4)], false, 15), // 15% does not fire
            ([(15, 10), (15, 10), (15, 10), (15, 10)], false, 40), // 40% does not fire
            ([(15, 10), (15, 10), (14, 11), (15, 10)], true, 41), // 41% fires
        ]
        for testCase in cases {
            let activity = (-3...0).enumerated().map { position, offset in
                let (moderate, vigorous) = testCase.days[position]
                return activityDay(offset, moderate: moderate, vigorous: vigorous)
            }
            let snapshot = await execute(activity: activity)
            if testCase.fires {
                let result = try #require(snapshot.intensityDistribution)
                #expect(abs(result.vigorousPercent - testCase.percent) < 0.0001)
            } else {
                #expect(snapshot.intensityDistribution == nil)
            }
        }
    }

    // MARK: - A3 Recovery Gap

    /// Baseline nights (offsets -36..-7) with watch-reported nightly HRV
    /// 100, hard days at offsets -8..-2, and per-night watch HRV for the
    /// trailing nights. Every night carries a session so the watch entries
    /// (dated the following morning) attribute to it.
    private func recoveryData(trailingHrv: [Int: Double]) -> (
        sessions: [SleepSessionTotal],
        watchHrvSummaries: [HrvSummaryPoint],
        activity: [DailyActivityTotal]
    ) {
        var sessions: [SleepSessionTotal] = []
        var summaries: [HrvSummaryPoint] = []
        for offset in stride(from: -36, through: -7, by: 1) {
            sessions.append(session(offset, deep: 100, light: 300, rem: 100))
            summaries.append(hrvSummary(offset, value: 100))
        }
        for offset in stride(from: -6, through: 0, by: 1) {
            sessions.append(session(offset, deep: 100, light: 300, rem: 100))
            summaries.append(hrvSummary(offset, value: trailingHrv[offset] ?? 100))
        }
        let activity = stride(from: -8, through: -2, by: 1).map {
            activityDay($0, moderate: 10, vigorous: 40) // vigorous > 30: hard day
        }
        return (sessions, summaries, activity)
    }

    @Test
    func recoveryGapFiresAt3SuppressedNights() async throws {
        let data = recoveryData(trailingHrv: [-6: 80, -5: 80, -4: 80])
        let snapshot = await execute(
            sessions: data.sessions,
            watchHrvSummaries: data.watchHrvSummaries,
            activity: data.activity
        )

        let result = try #require(snapshot.recoveryGap)
        #expect(result.suppressedNights == 3)
        #expect(result.baselineHrv == 100)
    }

    @Test
    func recoveryGapDoesNotFireAt2SuppressedNights() async throws {
        let data = recoveryData(trailingHrv: [-6: 80, -5: 80])
        let snapshot = await execute(
            sessions: data.sessions,
            watchHrvSummaries: data.watchHrvSummaries,
            activity: data.activity
        )

        #expect(snapshot.recoveryGap == nil)
    }

    // MARK: - A4 Consistency vs Intensity

    /// 14 days (offsets -13..0) alternating between two (steps, vigorous)
    /// values.
    private func cvData(stepsA: Int, stepsB: Int, vigorousA: Int, vigorousB: Int) -> [DailyActivityTotal] {
        (-13...0).map { offset in
            if offset % 2 == 0 {
                return activityDay(offset, vigorous: vigorousA, steps: stepsA)
            }
            return activityDay(offset, vigorous: vigorousB, steps: stepsB)
        }
    }

    @Test
    func consistencyFiresWithLowStepsCvAndHighVigorousCv() async throws {
        // Steps constant (CV 0), vigorous alternating 0/100 (CV 1.0).
        let snapshot = await execute(activity: cvData(stepsA: 1000, stepsB: 1000, vigorousA: 0, vigorousB: 100))

        let result = try #require(snapshot.consistency)
        #expect(abs(result.stepsCV) < 0.0001)
        #expect(abs(result.vigorousCV - 1.0) < 0.0001)
    }

    @Test
    func consistencyDoesNotFireWithStepsCvQuarter() async throws {
        // Steps CV 0.25 (750/1250), vigorous CV 0.7 (30/170): must not fire.
        let snapshot = await execute(activity: cvData(stepsA: 750, stepsB: 1250, vigorousA: 30, vigorousB: 170))

        #expect(snapshot.consistency == nil)
    }

    @Test
    func consistencyDoesNotFireWithVigorousCvBelowPointSix() async throws {
        // Steps CV 0.19 (810/1190), vigorous CV 0.59 (41/159): must not fire.
        let snapshot = await execute(activity: cvData(stepsA: 810, stepsB: 1190, vigorousA: 41, vigorousB: 159))

        #expect(snapshot.consistency == nil)
    }

    @Test
    func consistencyFiresWithVigorousCvAbovePointSix() async throws {
        // Steps CV 0.19 (810/1190), vigorous CV 0.61 (39/161): fires.
        let snapshot = await execute(activity: cvData(stepsA: 810, stepsB: 1190, vigorousA: 39, vigorousB: 161))

        let result = try #require(snapshot.consistency)
        #expect(abs(result.stepsCV - 0.19) < 0.0001)
        #expect(abs(result.vigorousCV - 0.61) < 0.0001)
    }

    // MARK: - A5 Weekly Structure

    private func weeklyData(workloads: [Int]) -> [DailyActivityTotal] {
        (-6...0).map { index in
            activityDay(index, moderate: workloads[index + 6], vigorous: 0)
        }
    }

    @Test
    func weeklyStructureFiresForSevenTrainingDays() async throws {
        let snapshot = await execute(activity: weeklyData(workloads: [50, 50, 50, 50, 50, 50, 50]))

        let result = try #require(snapshot.weeklyStructure)
        #expect(result.trainingDays == 7)
        #expect(result.suggestions.contains(.noRestDay))
        #expect(result.suggestions.contains(.tooManyTrainingDays))
    }

    @Test
    func weeklyStructureFiresForDominantLongestDay() async throws {
        let snapshot = await execute(activity: weeklyData(workloads: [0, 0, 0, 10, 10, 10, 100]))

        let result = try #require(snapshot.weeklyStructure)
        #expect(result.suggestions == [.longestDayDominant])
    }

    @Test
    func weeklyStructureFiresForClusteredRestDaysAtWeekStart() async throws {
        let snapshot = await execute(activity: weeklyData(workloads: [0, 0, 50, 50, 50, 50, 50]))

        let result = try #require(snapshot.weeklyStructure)
        #expect(result.suggestions == [.clusteredRestDays])
    }

    @Test
    func weeklyStructureFiresForClusteredRestDaysAtWeekEnd() async throws {
        let snapshot = await execute(activity: weeklyData(workloads: [50, 50, 50, 50, 50, 0, 0]))

        let result = try #require(snapshot.weeklyStructure)
        #expect(result.suggestions == [.clusteredRestDays])
    }

    @Test
    func weeklyStructureStaysBalancedForEvenWeek() async throws {
        let snapshot = await execute(activity: weeklyData(workloads: [50, 0, 50, 0, 50, 0, 50]))

        #expect(snapshot.weeklyStructure == nil)
    }

    @Test
    func weeklyStructureRequiresFourDaysWithData() async throws {
        let activity = (-2...0).map { activityDay($0, moderate: 50, vigorous: 0) }
        let snapshot = await execute(activity: activity)

        #expect(snapshot.weeklyStructure == nil)
    }

    // MARK: - R1 Training Readiness Score

    private struct NightSpec {
        var deep: Double = 100
        var light: Double = 300
        var rem: Double = 100
        var hrv: Double? = 100
        var rhr: Int? = 50
    }

    /// Standard readiness fixture: 30 baseline nights (offsets -36..-7) with
    /// deep 100 / light 300 / rem 100, watch-reported nightly HRV 100 and
    /// resting heart rate 50; recent nights (offsets -6..-1) overridable per
    /// night; 28 activity days (offsets -27..0) with chronic/acute
    /// workloads; `hardDays` are activity days flagged with active calories
    /// above 500 (hard without changing workload).
    private func readinessData(
        chronicWorkload: Int = 50,
        acuteWorkload: Int = 50,
        hardDays: Set<Int> = [],
        includeHrv: Bool = true,
        recentNights: [Int: NightSpec] = [:],
        customRestingHeartRates: [Int: MyDayStatsSnapshot.RestingHeartRateEntry] = [:]
    )
        -> (
            sessions: [SleepSessionTotal],
            watchHrvSummaries: [HrvSummaryPoint],
            watchRestingHeartRates: [MyDayStatsSnapshot.RestingHeartRateEntry],
            activity: [DailyActivityTotal]
        )
    {
        var sessions: [SleepSessionTotal] = []
        var summaries: [HrvSummaryPoint] = []
        var restingRates: [MyDayStatsSnapshot.RestingHeartRateEntry] = []
        for offset in stride(from: -36, through: -7, by: 1) {
            sessions.append(session(offset, deep: 100, light: 300, rem: 100))
            if includeHrv {
                summaries.append(hrvSummary(offset, value: 100))
            }
            restingRates.append(rhrEntry(offset, restingHeartRate: 50))
        }
        for offset in stride(from: -6, through: -1, by: 1) {
            let spec = recentNights[offset] ?? NightSpec()
            sessions.append(session(offset, deep: spec.deep, light: spec.light, rem: spec.rem))
            if includeHrv, let hrvValue = spec.hrv {
                summaries.append(hrvSummary(offset, value: hrvValue))
            }
            if let entry = customRestingHeartRates[offset] {
                restingRates.append(entry)
            } else if let rhr = spec.rhr {
                restingRates.append(rhrEntry(offset, restingHeartRate: rhr))
            }
        }
        var activity: [DailyActivityTotal] = []
        for offset in stride(from: -27, through: 0, by: 1) {
            let workload = offset >= -6 ? acuteWorkload : chronicWorkload
            activity.append(
                activityDay(
                    offset,
                    moderate: workload,
                    vigorous: 0,
                    activeCalories: hardDays.contains(offset) ? 600 : nil
                )
            )
        }
        return (sessions, summaries, restingRates, activity)
    }

    @Test
    func readinessCompositeWeightsProduceReadyBand() async throws {
        // Sub-scores: HRV ratio 1.2 -> 90, RHR ratio 0.9 inverted -> 70,
        // sleep ratios 1.15 -> 80, ACWR 1.0 -> 100, 0 suppressed -> 100.
        // Composite = 0.3*90 + 0.2*70 + 0.25*80 + 0.15*100 + 0.1*100 = 86.
        var lastNight = NightSpec()
        lastNight.deep = 115
        lastNight.light = 345
        lastNight.rem = 115
        lastNight.hrv = 120
        lastNight.rhr = 45
        let data = readinessData(recentNights: [-1: lastNight])
        let snapshot = await execute(
            sessions: data.sessions,
            watchHrvSummaries: data.watchHrvSummaries,
            watchRestingHeartRates: data.watchRestingHeartRates,
            activity: data.activity
        )

        let readiness = try #require(snapshot.readiness)
        #expect(readiness.score == 86)
        #expect(readiness.band == .ready)
        #expect(readiness.hrvSubScore == 90)
        #expect(readiness.rhrSubScore == 70)
        #expect(readiness.sleepSubScore == 80)
        #expect(readiness.loadSubScore == 100)
        #expect(readiness.recoverySubScore == 100)
        #expect(snapshot.baselineComplete == true)
    }

    @Test
    func readinessCompositeProducesModerateBand() async throws {
        // Sub-scores: HRV ratio 1.1 -> 70, RHR ratio 0.9 inverted -> 70,
        // sleep ratios 1.1 -> 70, ACWR 1.0 -> 100, 1 suppressed night -> 75.
        // Composite = 0.3*70 + 0.2*70 + 0.25*70 + 0.15*100 + 0.1*75 = 75.
        var lastNight = NightSpec()
        lastNight.deep = 110
        lastNight.light = 330
        lastNight.rem = 110
        lastNight.hrv = 110
        lastNight.rhr = 45
        var suppressedNight = NightSpec()
        suppressedNight.hrv = 80
        let data = readinessData(
            hardDays: [-4],
            recentNights: [-1: lastNight, -3: suppressedNight]
        )
        let snapshot = await execute(
            sessions: data.sessions,
            watchHrvSummaries: data.watchHrvSummaries,
            watchRestingHeartRates: data.watchRestingHeartRates,
            activity: data.activity
        )

        let readiness = try #require(snapshot.readiness)
        #expect(readiness.score == 75)
        #expect(readiness.band == .moderate)
        #expect(readiness.hrvSubScore == 70)
        #expect(readiness.rhrSubScore == 70)
        #expect(readiness.sleepSubScore == 70)
        #expect(readiness.loadSubScore == 100)
        #expect(readiness.recoverySubScore == 75)
    }

    @Test
    func readinessCompositeProducesRecoverBand() async throws {
        // Chronic days are hard (active calories) with workload 70, acute
        // days workload 30: ACWR = 0.5 -> load 50. Two suppressed nights
        // (offsets -6, -5, each after a hard chronic day) -> recovery 50.
        // All other sub-scores are neutral 50. Composite = 50.
        var suppressedA = NightSpec()
        suppressedA.hrv = 80
        var suppressedB = NightSpec()
        suppressedB.hrv = 80
        let data = readinessData(
            chronicWorkload: 70,
            acuteWorkload: 30,
            hardDays: Set(stride(from: -27, through: -7, by: 1)),
            recentNights: [-6: suppressedA, -5: suppressedB]
        )
        let snapshot = await execute(
            sessions: data.sessions,
            watchHrvSummaries: data.watchHrvSummaries,
            watchRestingHeartRates: data.watchRestingHeartRates,
            activity: data.activity
        )

        let readiness = try #require(snapshot.readiness)
        #expect(readiness.score == 50)
        #expect(readiness.band == .recover)
        #expect(readiness.hrvSubScore == 50)
        #expect(readiness.rhrSubScore == 50)
        #expect(readiness.sleepSubScore == 50)
        #expect(readiness.loadSubScore == 50)
        #expect(readiness.recoverySubScore == 50)
    }

    @Test
    func readinessBandBoundaries() {
        func make(_ score: Int) -> ReadinessScore {
            ReadinessScore(
                score: score,
                hrvSubScore: 0,
                rhrSubScore: 0,
                sleepSubScore: 0,
                loadSubScore: 0,
                recoverySubScore: 0
            )
        }

        #expect(make(100).band == .ready)
        #expect(make(80).band == .ready)
        #expect(make(79).band == .moderate)
        #expect(make(60).band == .moderate)
        #expect(make(59).band == .recover)
        #expect(make(0).band == .recover)
    }

    @Test
    func readinessAbsentWhileBaselineIncomplete() async throws {
        // Only 10 days with both sleep and activity data.
        var sessions: [SleepSessionTotal] = []
        var activity: [DailyActivityTotal] = []
        for offset in stride(from: -9, through: 0, by: 1) {
            sessions.append(session(offset, deep: 100, light: 300, rem: 100))
            activity.append(activityDay(offset, moderate: 50, vigorous: 0))
        }
        let snapshot = await execute(sessions: sessions, activity: activity)

        #expect(snapshot.baselineDays == 10)
        #expect(snapshot.baselineComplete == false)
        #expect(snapshot.readiness == nil)
    }

    @Test
    func readinessAbsentWhenHrvComponentMissing() async throws {
        let data = readinessData(includeHrv: false)
        let snapshot = await execute(
            sessions: data.sessions,
            watchRestingHeartRates: data.watchRestingHeartRates,
            activity: data.activity
        )

        #expect(snapshot.baselineComplete == true)
        #expect(snapshot.readiness == nil)
    }

    @Test
    func readinessRhrUsesWatchReportedRestingHeartRate() async throws {
        // Last night's watch entry reports 40 against a 50 baseline:
        // inverted ratio 0.8 -> sub-score 90. With ACWR 1.5 (load 50) and
        // everything else neutral (50), the composite is
        // 0.3*50 + 0.2*90 + 0.25*50 + 0.15*50 + 0.1*100 = 63.
        var lastNight = NightSpec()
        lastNight.rhr = 40
        let data = readinessData(acuteWorkload: 90, recentNights: [-1: lastNight])
        let snapshot = await execute(
            sessions: data.sessions,
            watchHrvSummaries: data.watchHrvSummaries,
            watchRestingHeartRates: data.watchRestingHeartRates,
            activity: data.activity
        )

        let readiness = try #require(snapshot.readiness)
        #expect(readiness.rhrSubScore == 90)
        #expect(readiness.score == 63)
        #expect(readiness.band == .moderate)
    }

    // MARK: - Activity-minute sufficiency

    @Test
    func minuteLessActivityTotalsYieldInsufficientMinutes() async throws {
        // The post-workout-import shape: sleep sessions plus activity
        // totals without moderate/vigorous minutes. The baseline
        // completes, but no minute-dependent computer had input, so every
        // insight result is nil and the snapshot reports insufficient
        // minutes — not balanced trends.
        let offsets = stride(from: -29, through: 0, by: 1)
        let sessions = offsets.map { session($0, deep: 100, light: 300, rem: 100) }
        let activity = offsets.map { activityDay($0, steps: 5000) }

        let snapshot = await execute(sessions: sessions, activity: activity)

        #expect(snapshot.baselineComplete == true)
        #expect(snapshot.intensityDays.isEmpty)
        #expect(snapshot.activityMinutesSufficient == false)
        #expect(snapshot.readiness == nil)
        #expect(snapshot.trainingLoad == nil)
        #expect(snapshot.intensityDistribution == nil)
        #expect(snapshot.recoveryGap == nil)
        #expect(snapshot.consistency == nil)
        #expect(snapshot.weeklyStructure == nil)
        #expect(snapshot.deepSleepDebt == nil)
        #expect(snapshot.sleepPerformance == nil)
        #expect(snapshot.remTrend == nil)
        #expect(snapshot.sleepRegularity == nil)
    }

    @Test
    func minutePopulatedTrailingWeekYieldsSufficientMinutes() async throws {
        // Four of the trailing seven days carry recorded (zero) minutes:
        // the week-scale computers had input, so the snapshot reports
        // sufficient minutes.
        let activity = stride(from: -6, through: -3, by: 1).map {
            activityDay($0, moderate: 0, vigorous: 0)
        }

        let snapshot = await execute(activity: activity)

        #expect(snapshot.intensityDays.count == 4)
        #expect(snapshot.activityMinutesSufficient == true)
    }

    // MARK: - Nocturnal chart and missing data

    @Test
    func nocturnalHrvChartStampsNightAtSessionStart() async throws {
        // The watch summary for the night of day -1 is dated the morning of
        // day 0, after the session's 06:00 wake time: day-level attribution
        // maps it to the evening-keyed night -1, and the chart stamps the
        // night at the actual time-to-bed.
        let snapshot = await execute(
            sessions: [session(-1, hour: 22, deep: 100, light: 300, rem: 100)],
            watchHrvSummaries: [hrvSummary(-1, value: 90)]
        )

        #expect(snapshot.nocturnalHrv == [
            ChartPoint(date: date(offset: -1, hour: 22), value: 90),
        ])
    }

    @Test
    func rawSamplesAloneProduceNoNightlyValues() async throws {
        // The pipeline no longer fetches raw samples: stubbing them has no
        // effect, and without watch entries no nightly values exist.
        let data = readinessData()
        let repository = makeRepository(sessions: data.sessions, activity: data.activity)
        repository.hrvPointsDeviceIdStringSinceDateHrvPointReturnValue = [
            HrvPoint(timestamp: date(offset: -1, hour: 23), value: 50),
        ]
        repository.heartRateHistoryDeviceIdStringSinceDateHeartRatePointReturnValue = [
            HeartRatePoint(timestamp: date(offset: -1, hour: 23), heartRate: 50),
        ]

        let snapshot = await HealthInsights(repository: repository).execute(deviceId: "device-1", now: now)

        #expect(!repository.hrvPointsDeviceIdStringSinceDateHrvPointCalled)
        #expect(!repository.heartRateHistoryDeviceIdStringSinceDateHeartRatePointCalled)
        #expect(snapshot.baselineComplete == true)
        #expect(snapshot.readiness == nil)
        #expect(snapshot.nocturnalHrv.isEmpty)
    }

    @Test
    func emptyRepositoryProducesEmptySnapshot() async throws {
        let snapshot = await execute()

        #expect(snapshot.isEmpty == true)
        #expect(snapshot.readiness == nil)
        #expect(snapshot.baselineDays == 0)
        #expect(snapshot.baselineComplete == false)
        #expect(snapshot.deepSleepDebt == nil)
        #expect(snapshot.sleepPerformance == nil)
        #expect(snapshot.remTrend == nil)
        #expect(snapshot.sleepRegularity == nil)
        #expect(snapshot.trainingLoad == nil)
        #expect(snapshot.intensityDistribution == nil)
        #expect(snapshot.recoveryGap == nil)
        #expect(snapshot.consistency == nil)
        #expect(snapshot.weeklyStructure == nil)
    }
}
