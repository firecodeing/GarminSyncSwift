import Foundation
import Testing
@testable import Domain

struct GraphSeriesTests {
    // MARK: - Window boundaries

    @Test
    func dayRangeQueriesLast24Hours() async throws {
        let (useCase, healthStats, _) = makeUseCase()
        let now = fixedDate(hour: 12)

        _ = await useCase.execute(deviceId: "device-1", metric: .heartRate, range: .day, now: now)

        let invocations = healthStats.heartRateHistoryDeviceIdStringSinceDateHeartRatePointReceivedInvocations
        let request = try #require(invocations.first)
        #expect(request.deviceId == "device-1")
        #expect(request.since == now.addingTimeInterval(-24 * 60 * 60))
    }

    @Test
    func weekRangeQueriesLast7Days() async throws {
        let (useCase, healthStats, _) = makeUseCase()
        let now = fixedDate(hour: 12)
        // The week range fetches the calendar week: the start of the day
        // six days before today (GraphRange.week.startDate), never a
        // rolling 7x24h window.
        let expectedStart = Calendar.current.date(
            byAdding: .day,
            value: -6,
            to: Calendar.current.startOfDay(for: now)
        )

        _ = await useCase.execute(deviceId: "device-1", metric: .heartRate, range: .week, now: now)

        let invocations = healthStats.heartRateHistoryDeviceIdStringSinceDateHeartRatePointReceivedInvocations
        let request = try #require(invocations.first)
        #expect(request.since == expectedStart)
    }

    @Test
    func monthRangeQueriesLast30Days() async throws {
        let (useCase, healthStats, _) = makeUseCase()
        let now = fixedDate(hour: 12)

        _ = await useCase.execute(deviceId: "device-1", metric: .heartRate, range: .month, now: now)

        let invocations = healthStats.heartRateHistoryDeviceIdStringSinceDateHeartRatePointReceivedInvocations
        let request = try #require(invocations.first)
        #expect(request.since == now.addingTimeInterval(-30 * 24 * 60 * 60))
    }

    @Test
    func yearRangeQueriesLast12Months() async throws {
        let (useCase, healthStats, _) = makeUseCase()
        let now = fixedDate(hour: 12)
        let expectedStart = try #require(
            Calendar.current.date(byAdding: .month, value: -12, to: now)
        )

        _ = await useCase.execute(deviceId: "device-1", metric: .heartRate, range: .year, now: now)

        let invocations = healthStats.heartRateHistoryDeviceIdStringSinceDateHeartRatePointReceivedInvocations
        let request = try #require(invocations.first)
        #expect(request.since == expectedStart)
    }

    @Test
    func samplesBeforeWindowStartAreDropped() async throws {
        let (useCase, healthStats, _) = makeUseCase()
        let now = fixedDate(hour: 12)
        let start = now.addingTimeInterval(-24 * 60 * 60)
        let inside = HeartRatePoint(timestamp: now.addingTimeInterval(-60), heartRate: 120)
        let outside = HeartRatePoint(timestamp: start.addingTimeInterval(-60), heartRate: 110)
        healthStats.heartRateHistoryDeviceIdStringSinceDateHeartRatePointReturnValue = [outside, inside]

        let snapshot = await useCase.execute(deviceId: "device-1", metric: .heartRate, range: .day, now: now)

        #expect(snapshot.points == [GraphSeriesSnapshot.Point(date: inside.timestamp, value: 120)])
    }

    // MARK: - Bucketing rules

    @Test
    func dayRangeKeepsRawSamplesBelowThreshold() async throws {
        let (useCase, healthStats, _) = makeUseCase()
        let now = fixedDate(hour: 12)
        let samples = (0..<5).map { hour in
            HeartRatePoint(
                timestamp: now.addingTimeInterval(-Double(hour) * 3600),
                heartRate: 100 + hour
            )
        }
        healthStats.heartRateHistoryDeviceIdStringSinceDateHeartRatePointReturnValue = samples

        let snapshot = await useCase.execute(deviceId: "device-1", metric: .heartRate, range: .day, now: now)

        #expect(snapshot.points.count == 5)
        #expect(snapshot.points.map(\.value) == [104, 103, 102, 101, 100])
    }

    @Test
    func dayRangeKeepsRawSamplesAtThreshold() async throws {
        let (useCase, healthStats, _) = makeUseCase()
        let now = fixedDate(hour: 12)
        let start = now.addingTimeInterval(-24 * 60 * 60)
        let samples = (0..<500).map { index in
            HeartRatePoint(
                timestamp: start.addingTimeInterval(Double(index)),
                heartRate: 100
            )
        }
        healthStats.heartRateHistoryDeviceIdStringSinceDateHeartRatePointReturnValue = samples

        let snapshot = await useCase.execute(deviceId: "device-1", metric: .heartRate, range: .day, now: now)

        #expect(snapshot.points.count == 500)
    }

    @Test
    func dayRangeAggregatesIntoHourlyBucketsPastThreshold() async throws {
        let (useCase, healthStats, _) = makeUseCase()
        let now = fixedDate(hour: 12)
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        // 600 samples across today's first 12 hours (50 per hour).
        let samples = (0..<12).flatMap { hour in
            (0..<50).map { minute in
                HeartRatePoint(
                    timestamp: calendar.date(byAdding: .minute, value: hour * 60 + minute, to: today) ?? today,
                    heartRate: hour * 100 + minute
                )
            }
        }
        healthStats.heartRateHistoryDeviceIdStringSinceDateHeartRatePointReturnValue = samples

        let snapshot = await useCase.execute(deviceId: "device-1", metric: .heartRate, range: .day, now: now)

        #expect(snapshot.points.count == 12)
        for (index, point) in snapshot.points.enumerated() {
            #expect(calendar.component(.hour, from: point.date) == index)
            #expect(calendar.component(.minute, from: point.date) == 0)
            #expect(point.value == Double(index * 100) + 24.5)
        }
    }

    @Test
    func weekRangeUsesHourlyBucketsWithAverages() async throws {
        let (useCase, healthStats, _) = makeUseCase()
        let now = fixedDate(hour: 12)
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let hourA = calendar.date(byAdding: .hour, value: 8, to: today) ?? today
        let hourB = calendar.date(byAdding: .hour, value: 9, to: today) ?? today
        healthStats.heartRateHistoryDeviceIdStringSinceDateHeartRatePointReturnValue = [
            HeartRatePoint(timestamp: hourA, heartRate: 100),
            HeartRatePoint(timestamp: hourA.addingTimeInterval(60), heartRate: 110),
            HeartRatePoint(timestamp: hourB, heartRate: 200),
        ]

        let snapshot = await useCase.execute(deviceId: "device-1", metric: .heartRate, range: .week, now: now)

        #expect(snapshot.points.count == 2)
        #expect(snapshot.points[0].value == 105)
        #expect(snapshot.points[1].value == 200)
        #expect(calendar.component(.minute, from: snapshot.points[0].date) == 0)
    }

    @Test
    func monthRangeUsesDailyBuckets() async throws {
        let (useCase, healthStats, _) = makeUseCase()
        let now = fixedDate(hour: 12)
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        healthStats.heartRateHistoryDeviceIdStringSinceDateHeartRatePointReturnValue = [
            HeartRatePoint(timestamp: today.addingTimeInterval(3600), heartRate: 100),
            HeartRatePoint(timestamp: today.addingTimeInterval(7200), heartRate: 140),
            HeartRatePoint(timestamp: yesterday.addingTimeInterval(3600), heartRate: 80),
        ]

        let snapshot = await useCase.execute(deviceId: "device-1", metric: .heartRate, range: .month, now: now)

        #expect(snapshot.points.count == 2)
        #expect(snapshot.points[0].date == yesterday)
        #expect(snapshot.points[0].value == 80)
        #expect(snapshot.points[1].date == today)
        #expect(snapshot.points[1].value == 120)
    }

    @Test
    func yearRangeUsesDailyBucketsForLineMetrics() async throws {
        let (useCase, healthStats, _) = makeUseCase()
        let now = fixedDate(hour: 12)
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let earlier = calendar.date(byAdding: .month, value: -3, to: today) ?? today
        healthStats.heartRateHistoryDeviceIdStringSinceDateHeartRatePointReturnValue = [
            HeartRatePoint(timestamp: today.addingTimeInterval(3600), heartRate: 100),
            HeartRatePoint(timestamp: earlier.addingTimeInterval(3600), heartRate: 90),
        ]

        let snapshot = await useCase.execute(deviceId: "device-1", metric: .heartRate, range: .year, now: now)

        #expect(snapshot.points.count == 2)
        #expect(snapshot.points[0].date == earlier)
        #expect(snapshot.points[1].date == today)
    }

    // MARK: - Empty states

    @Test
    func emptyRangeProducesEmptySeriesWithoutFabricatedValues() async {
        let (useCase, _, _) = makeUseCase()

        let snapshot = await useCase.execute(
            deviceId: "device-1",
            metric: .heartRate,
            range: .year,
            now: Date()
        )

        #expect(snapshot.points.isEmpty)
        #expect(snapshot.hrvSummary == nil)
        #expect(snapshot.markers.isEmpty)
        #expect(snapshot.sleepSessions.isEmpty)
    }

    // MARK: - Extras

    @Test
    func hrvSnapshotCarriesSummaryForReferenceBand() async throws {
        let (useCase, _, myDay) = makeUseCase()
        let now = fixedDate(hour: 12)
        let summary = MyDayStatsSnapshot.HrvSummary(
            weeklyAverage: 45,
            lastNightAverage: 50,
            baselineBalancedLower: 40,
            baselineBalancedUpper: 60
        )
        myDay.latestHrvSummaryDeviceIdStringMyDayStatsSnapshotHrvSummaryReturnValue = summary
        myDay.hrvSamplesDeviceIdStringSinceDateMyDayStatsSnapshotHrvPointReturnValue = [
            MyDayStatsSnapshot.HrvPoint(timestamp: now.addingTimeInterval(-60), value: 50),
        ]

        let snapshot = await useCase.execute(deviceId: "device-1", metric: .hrv, range: .day, now: now)

        #expect(snapshot.hrvSummary == summary)
        #expect(snapshot.points.count == 1)
    }

    @Test
    func stressDayRangeUsesHourlyBucketsAndFiltersMarkers() async throws {
        let (useCase, _, myDay) = makeUseCase()
        let now = fixedDate(hour: 12)
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: now)
        let nextDay = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        // Anchor the window on the end of the selected day (the stress detail
        // passes now = end of day), so the window is exactly that day.
        let windowEnd = nextDay
        let hourA = day.addingTimeInterval(8 * 3600)
        let hourB = day.addingTimeInterval(9 * 3600)
        myDay.stressSamplesDeviceIdStringFromDateToDateMyDayStatsSnapshotStressPointReturnValue = [
            MyDayStatsSnapshot.StressPoint(timestamp: hourA, value: 20),
            MyDayStatsSnapshot.StressPoint(timestamp: hourA.addingTimeInterval(60), value: 40),
            MyDayStatsSnapshot.StressPoint(timestamp: hourB, value: 80),
        ]
        myDay.activityMarkersDeviceIdStringFromDateToDateMyDayStatsSnapshotActivityMarkerReturnValue = [
            MyDayStatsSnapshot.ActivityMarker(date: hourA, title: "Run"),
            MyDayStatsSnapshot.ActivityMarker(
                date: windowEnd.addingTimeInterval(3600),
                title: "Outside"
            ),
        ]

        let snapshot = await useCase.execute(
            deviceId: "device-1",
            metric: .stress,
            range: .day,
            now: windowEnd
        )

        #expect(snapshot.points.count == 2)
        #expect(snapshot.points[0].value == 30)
        #expect(snapshot.points[1].value == 80)
        #expect(calendar.component(.hour, from: snapshot.points[0].date) == 8)
        #expect(snapshot.markers.map(\.title) == ["Run"])
    }

    // MARK: - Activity samples

    @Test
    func activityDayRangeKeepsRawPerSamplePointsPastTheThreshold() async throws {
        let (useCase, healthStats, _) = makeUseCase()
        let now = fixedDate(hour: 12)
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        // 600 minute-level samples across the day's first 10 hours —
        // past the line metrics' 500-sample raw threshold.
        let samples = (0..<600).map { minute in
            ActivitySamplePoint(
                timestamp: calendar.date(byAdding: .minute, value: minute, to: today) ?? today,
                steps: 10 + minute
            )
        }
        healthStats.activitySampleHistoryDeviceIdStringSinceDateActivitySamplePointReturnValue = samples

        let snapshot = await useCase.execute(deviceId: "device-1", metric: .steps, range: .day, now: now)

        // AC2.1: the day range always keeps the raw per-sample points —
        // no hourly buckets, no single daily total, no threshold fallback.
        #expect(snapshot.points.count == 600)
        #expect(snapshot.points.first?.value == 10)
        #expect(snapshot.points.last?.value == 609)
        // The activity series no longer reads the daily totals.
        #expect(healthStats.dailyActivityTotalsDeviceIdStringSinceDateDailyActivityTotalCallsCount == 0)
    }

    @Test
    func activityWeekRangeSumsIntoHourlyBuckets() async throws {
        let (useCase, healthStats, _) = makeUseCase()
        let now = fixedDate(hour: 12)
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let hourA = calendar.date(byAdding: .hour, value: 8, to: today) ?? today
        let hourB = calendar.date(byAdding: .hour, value: 9, to: today) ?? today
        healthStats.activitySampleHistoryDeviceIdStringSinceDateActivitySamplePointReturnValue = [
            ActivitySamplePoint(timestamp: hourA, steps: 100),
            ActivitySamplePoint(timestamp: hourA.addingTimeInterval(60), steps: 50),
            ActivitySamplePoint(timestamp: hourB, steps: 200),
        ]

        let snapshot = await useCase.execute(deviceId: "device-1", metric: .steps, range: .week, now: now)

        // AC2.2: week points are hourly bucket starts with summed values.
        #expect(snapshot.points.count == 2)
        #expect(snapshot.points[0].date == hourA)
        #expect(snapshot.points[0].value == 150)
        #expect(snapshot.points[1].date == hourB)
        #expect(snapshot.points[1].value == 200)
    }

    @Test
    func activityMonthRangeSumsIntoDailyBuckets() async throws {
        let (useCase, healthStats, _) = makeUseCase()
        let now = fixedDate(hour: 12)
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        healthStats.activitySampleHistoryDeviceIdStringSinceDateActivitySamplePointReturnValue = [
            ActivitySamplePoint(timestamp: today.addingTimeInterval(3_600), steps: 100),
            ActivitySamplePoint(timestamp: today.addingTimeInterval(7_200), steps: 140),
            ActivitySamplePoint(timestamp: yesterday.addingTimeInterval(3_600), steps: 80),
        ]

        let snapshot = await useCase.execute(deviceId: "device-1", metric: .steps, range: .month, now: now)

        // AC2.2/AC2.4: month points are daily bucket starts; each bucket
        // sums the day's samples — the same sum dailyActivityTotals
        // reports for that day (both sum the same stored samples).
        #expect(snapshot.points == [
            GraphSeriesSnapshot.Point(date: yesterday, value: 80),
            GraphSeriesSnapshot.Point(date: today, value: 240),
        ])
    }

    @Test
    func activityYearRangeSumsIntoMonthlyBuckets() async throws {
        let (useCase, healthStats, _) = makeUseCase()
        let now = fixedDate(hour: 12)
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        // Two days in the month three months ago, one day two months ago —
        // all inside the 12-month window regardless of the current date.
        let olderMonth = calendar.date(byAdding: .month, value: -3, to: today) ?? today
        let recentMonth = calendar.date(byAdding: .month, value: -2, to: today) ?? today
        let olderComponents = calendar.dateComponents([.year, .month], from: olderMonth)
        let recentComponents = calendar.dateComponents([.year, .month], from: recentMonth)
        let olderDay = calendar.date(
            from: DateComponents(year: olderComponents.year, month: olderComponents.month, day: 10)
        ) ?? olderMonth
        let olderDayLater = calendar.date(
            from: DateComponents(year: olderComponents.year, month: olderComponents.month, day: 20)
        ) ?? olderMonth
        let recentDay = calendar.date(
            from: DateComponents(year: recentComponents.year, month: recentComponents.month, day: 5)
        ) ?? recentMonth
        healthStats.activitySampleHistoryDeviceIdStringSinceDateActivitySamplePointReturnValue = [
            ActivitySamplePoint(timestamp: olderDay, steps: 100),
            ActivitySamplePoint(timestamp: olderDayLater, steps: 200),
            ActivitySamplePoint(timestamp: recentDay, steps: 50),
        ]

        let snapshot = await useCase.execute(deviceId: "device-1", metric: .steps, range: .year, now: now)

        // AC2.2/AC5.4: year points are monthly bucket starts (12 monthly
        // bars at most), never daily points.
        let olderMonthStart = calendar.date(
            from: calendar.dateComponents([.year, .month], from: olderMonth)
        ) ?? olderMonth
        let recentMonthStart = calendar.date(
            from: calendar.dateComponents([.year, .month], from: recentMonth)
        ) ?? recentMonth
        #expect(snapshot.points == [
            GraphSeriesSnapshot.Point(date: olderMonthStart, value: 300),
            GraphSeriesSnapshot.Point(date: recentMonthStart, value: 50),
        ])
    }

    @Test
    func activitySamplesWithoutTheMetricValueProduceNoPoint() async throws {
        let (useCase, healthStats, _) = makeUseCase()
        let now = fixedDate(hour: 12)
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let withSteps = ActivitySamplePoint(
            timestamp: today.addingTimeInterval(3_600),
            steps: 100
        )
        let withCaloriesOnly = ActivitySamplePoint(
            timestamp: today.addingTimeInterval(7_200),
            calories: 40
        )
        healthStats.activitySampleHistoryDeviceIdStringSinceDateActivitySamplePointReturnValue = [
            withSteps, withCaloriesOnly,
        ]

        // AC2.3: a sample lacking the metric's value produces no
        // zero-valued point — values are never fabricated.
        let stepsSnapshot = await useCase.execute(deviceId: "device-1", metric: .steps, range: .day, now: now)
        #expect(stepsSnapshot.points == [
            GraphSeriesSnapshot.Point(date: withSteps.timestamp, value: 100),
        ])
        let caloriesSnapshot = await useCase.execute(
            deviceId: "device-1",
            metric: .calories,
            range: .day,
            now: now
        )
        #expect(caloriesSnapshot.points == [
            GraphSeriesSnapshot.Point(date: withCaloriesOnly.timestamp, value: 40),
        ])
    }

    @Test
    func activityIntensiveMinutesCombineModerateAndVigorousPerSample() async throws {
        let (useCase, healthStats, _) = makeUseCase()
        let now = fixedDate(hour: 12)
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let withMinutes = ActivitySamplePoint(
            timestamp: today.addingTimeInterval(3_600),
            moderateMinutes: 20,
            vigorousMinutes: 5
        )
        let withoutMinutes = ActivitySamplePoint(
            timestamp: today.addingTimeInterval(7_200),
            steps: 100
        )
        healthStats.activitySampleHistoryDeviceIdStringSinceDateActivitySamplePointReturnValue = [
            withMinutes, withoutMinutes,
        ]

        let snapshot = await useCase.execute(
            deviceId: "device-1",
            metric: .intensiveMinutes,
            range: .day,
            now: now
        )

        // The sample without any minutes value is skipped, never
        // fabricated as a zero point.
        #expect(snapshot.points == [
            GraphSeriesSnapshot.Point(date: withMinutes.timestamp, value: 25),
        ])
    }

    // MARK: - Sleep

    @Test
    func sleepSnapshotFiltersSessionsAndCarriesStageEvents() async throws {
        let (useCase, _, myDay) = makeUseCase()
        let now = fixedDate(hour: 12)
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let lastNight = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let oldNight = calendar.date(byAdding: .day, value: -40, to: today) ?? today
        let session = MyDayStatsSnapshot.SleepSession(
            startDate: lastNight,
            endDate: lastNight.addingTimeInterval(8 * 3600),
            deepDuration: 3600,
            lightDuration: 7200,
            remDuration: 5400,
            awakeDuration: 600,
            overallScore: 84
        )
        let oldSession = MyDayStatsSnapshot.SleepSession(
            startDate: oldNight,
            endDate: oldNight.addingTimeInterval(8 * 3600),
            deepDuration: 1800,
            lightDuration: 3600,
            remDuration: 2700,
            awakeDuration: 300,
            overallScore: 70
        )
        myDay.recentSleepSessionsDeviceIdStringSinceDateMyDayStatsSnapshotSleepSessionReturnValue = [
            oldSession, session,
        ]
        myDay.latestSleepSessionDeviceIdStringMyDayStatsSnapshotSleepSessionReturnValue = session
        myDay.stubSleepStageEvents([
            MyDayStatsSnapshot.SleepStageEvent(
                startDate: lastNight.addingTimeInterval(3600),
                endDate: lastNight.addingTimeInterval(7200),
                stage: "deep"
            ),
        ])

        let snapshot = await useCase.execute(deviceId: "device-1", metric: .sleep, range: .month, now: now)

        #expect(snapshot.sleepSessions == [session])
        #expect(snapshot.latestSleepSession == session)
        #expect(snapshot.sleepStageEvents.count == 1)
        #expect(snapshot.sleepStageEvents.first?.stage == "deep")
    }

    // MARK: - Helpers

    @Test
    func samplesAfterNowAreDropped() async throws {
        let (useCase, healthStats, _) = makeUseCase()
        let now = fixedDate(hour: 12)
        let inside = HeartRatePoint(timestamp: now.addingTimeInterval(-60), heartRate: 120)
        let future = HeartRatePoint(timestamp: now.addingTimeInterval(3_600), heartRate: 99)
        healthStats.heartRateHistoryDeviceIdStringSinceDateHeartRatePointReturnValue = [inside, future]

        let snapshot = await useCase.execute(deviceId: "device-1", metric: .heartRate, range: .day, now: now)

        // The now-anchor bounds the window at both ends, so per-day
        // anchoring never leaks later days into the series.
        #expect(snapshot.points.map(\.value) == [120])
    }

    /// A fixed date at the given hour of the current day, in the test
    /// calendar, so bucketing assertions are timezone-independent.
    private func fixedDate(hour: Int) -> Date {
        let calendar = Calendar.current
        var components = calendar.dateComponents([.year, .month, .day], from: Date())
        components.hour = hour
        return calendar.date(from: components) ?? Date()
    }

    private func makeUseCase() -> (GraphSeries, HealthStatsRepositoryMock, MyDayStatsRepositoryMock) {
        let healthStats = HealthStatsRepositoryMock()
        healthStats.heartRateHistoryDeviceIdStringSinceDateHeartRatePointReturnValue = []
        healthStats.activitySampleHistoryDeviceIdStringSinceDateActivitySamplePointReturnValue = []
        healthStats.dailyActivityTotalsDeviceIdStringSinceDateDailyActivityTotalReturnValue = []
        let myDay = MyDayStatsRepositoryMock()
        myDay.bodyBatterySamplesDeviceIdStringSinceDateMyDayStatsSnapshotBodyBatteryPointReturnValue = []
        myDay.hrvSamplesDeviceIdStringSinceDateMyDayStatsSnapshotHrvPointReturnValue = []
        myDay.latestHrvSummaryDeviceIdStringMyDayStatsSnapshotHrvSummaryReturnValue = nil
        myDay.stressSamplesDeviceIdStringFromDateToDateMyDayStatsSnapshotStressPointReturnValue = []
        myDay.activityMarkersDeviceIdStringFromDateToDateMyDayStatsSnapshotActivityMarkerReturnValue = []
        myDay.recentSleepSessionsDeviceIdStringSinceDateMyDayStatsSnapshotSleepSessionReturnValue = []
        myDay.latestSleepSessionDeviceIdStringMyDayStatsSnapshotSleepSessionReturnValue = nil
        myDay.stubSleepStageEvents([])
        let useCase = GraphSeries(
            healthStatsRepository: healthStats,
            myDayStatsRepository: myDay
        )
        return (useCase, healthStats, myDay)
    }
}

extension MyDayStatsRepositoryMock {
    /// Short-name stub for the generated sleep-stage-events return value,
    /// whose Sourcery property name exceeds the line-length limit.
    fileprivate func stubSleepStageEvents(_ events: [MyDayStatsSnapshot.SleepStageEvent]) {
        sleepStageEventsDeviceIdStringSessionMyDayStatsSnapshotSleepSessionMyDayStatsSnapshotSleepStageEventReturnValue
            = events
    }
}
