import Foundation
import Testing
@testable import GarminSyncIos

/// Locks the derived resting heart rate use case (AC-D1, plan section
/// 4.1, assumption A4): per calendar day, the mean of HR samples inside
/// the night's sleep-session window when one exists, else the day's
/// minimum hourly-bucket mean; days with no samples yield no point —
/// never a fabricated value. Also locks the 30-day average and the
/// delta vs the previous calendar day.
struct RestingHeartRateStatsTests {
    private let now = Date(timeIntervalSince1970: 1_772_000_000)

    private var calendar: Calendar { Calendar.current }

    private var today: Date { calendar.startOfDay(for: now) }

    private func makeUseCase(
        heartRates: [HeartRatePoint],
        sessions: [MyDayStatsSnapshot.SleepSession] = []
    ) -> RestingHeartRateStats {
        let healthStats = HealthStatsRepositoryMock()
        healthStats.heartRateHistoryDeviceIdStringSinceDateHeartRatePointReturnValue = heartRates
        let myDayStats = MyDayStatsRepositoryMock()
        myDayStats
            .recentSleepSessionsDeviceIdStringSinceDateMyDayStatsSnapshotSleepSessionReturnValue = sessions
        return RestingHeartRateStats(
            healthStatsRepository: healthStats,
            myDayStatsRepository: myDayStats
        )
    }

    private func session(start: Date, end: Date?) -> MyDayStatsSnapshot.SleepSession {
        MyDayStatsSnapshot.SleepSession(
            startDate: start,
            endDate: end,
            deepDuration: 3_600,
            lightDuration: 7_200,
            remDuration: 5_400,
            awakeDuration: 600,
            overallScore: nil
        )
    }

    @Test
    func sleepWindowMeanIsUsedWhenNightSessionExists() async throws {
        // A session spanning today's midnight (started yesterday
        // 22:00, ends today 06:00) with samples inside the window;
        // daytime samples must not affect the window mean.
        let nightSession = session(
            start: today.addingTimeInterval(-2 * 3_600),
            end: today.addingTimeInterval(6 * 3_600)
        )
        let heartRates = [
            HeartRatePoint(timestamp: today.addingTimeInterval(-3_600), heartRate: 50),
            HeartRatePoint(timestamp: today.addingTimeInterval(3_600), heartRate: 52),
            HeartRatePoint(timestamp: today.addingTimeInterval(7_200), heartRate: 54),
            HeartRatePoint(timestamp: today.addingTimeInterval(10 * 3_600), heartRate: 90),
            HeartRatePoint(timestamp: today.addingTimeInterval(12 * 3_600), heartRate: 80),
        ]
        let useCase = makeUseCase(heartRates: heartRates, sessions: [nightSession])

        let snapshot = await useCase.execute(deviceId: "device-1", now: now)

        // Window mean (50 + 52 + 54) / 3 = 52; the hourly-bucket
        // fallback would give 53 — the window rule must win.
        #expect(snapshot.latest?.bpm == 52)
        let todayPoint = try #require(snapshot.days.first { calendar.isDate($0.date, inSameDayAs: today) })
        #expect(todayPoint.value == 52)
    }

    @Test
    func fallsBackToMinimumHourlyBucketMeanWhenNoNightSession() async throws {
        // No session spans today's midnight: the day's minimum
        // hourly-bucket mean wins (hour 3 = 48 is the coolest bucket).
        let heartRates = [
            HeartRatePoint(timestamp: today.addingTimeInterval(3 * 3_600), heartRate: 48),
            HeartRatePoint(timestamp: today.addingTimeInterval(12 * 3_600), heartRate: 80),
            HeartRatePoint(timestamp: today.addingTimeInterval(15 * 3_600), heartRate: 70),
        ]
        let useCase = makeUseCase(heartRates: heartRates)

        let snapshot = await useCase.execute(deviceId: "device-1", now: now)

        #expect(snapshot.latest?.bpm == 48)
        let todayPoint = try #require(snapshot.days.first { calendar.isDate($0.date, inSameDayAs: today) })
        #expect(todayPoint.value == 48)
    }

    @Test
    func dayWithoutSamplesProducesNoPoint() async throws {
        // Samples exist for today only; yesterday yields no point —
        // never a fabricated value.
        let heartRates = [
            HeartRatePoint(timestamp: today.addingTimeInterval(3 * 3_600), heartRate: 60),
        ]
        let useCase = makeUseCase(heartRates: heartRates)

        let snapshot = await useCase.execute(deviceId: "device-1", now: now)

        #expect(snapshot.days.count == 1)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)
        #expect(
            !snapshot.days.contains { calendar.isDate($0.date, inSameDayAs: yesterday ?? today) }
        )
    }

    @Test
    func thirtyDayAverageAndDeltaVsPreviousDay() async throws {
        // No sessions: yesterday's bucket mean is 50, today's is 53.
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let heartRates = [
            HeartRatePoint(timestamp: yesterday.addingTimeInterval(3 * 3_600), heartRate: 50),
            HeartRatePoint(timestamp: today.addingTimeInterval(3 * 3_600), heartRate: 53),
        ]
        let useCase = makeUseCase(heartRates: heartRates)

        let snapshot = await useCase.execute(deviceId: "device-1", now: now)

        #expect(snapshot.latest?.bpm == 53)
        // Average of 50 and 53 = 51.5, rounded to 52.
        #expect(snapshot.thirtyDayAverage == 52)
        #expect(snapshot.deltaFromPreviousDay == 3)
    }

    @Test
    func deltaIsNilWhenPreviousDayHasNoPoint() async {
        let heartRates = [
            HeartRatePoint(timestamp: today.addingTimeInterval(3 * 3_600), heartRate: 60),
        ]
        let useCase = makeUseCase(heartRates: heartRates)

        let snapshot = await useCase.execute(deviceId: "device-1", now: now)

        #expect(snapshot.deltaFromPreviousDay == nil)
        #expect(snapshot.thirtyDayAverage == 60)
    }

    @Test
    func windowWithoutSamplesFallsBackToHourlyBuckets() async throws {
        // A session spans today's midnight but contains no samples;
        // the day's samples after the window fall back to the hourly
        // bucket rule.
        let nightSession = session(
            start: today.addingTimeInterval(-2 * 3_600),
            end: today.addingTimeInterval(6 * 3_600)
        )
        let heartRates = [
            HeartRatePoint(timestamp: today.addingTimeInterval(10 * 3_600), heartRate: 70),
        ]
        let useCase = makeUseCase(heartRates: heartRates, sessions: [nightSession])

        let snapshot = await useCase.execute(deviceId: "device-1", now: now)

        #expect(snapshot.latest?.bpm == 70)
    }

    @Test
    func emptyHistoryYieldsEmptySnapshot() async {
        let useCase = makeUseCase(heartRates: [])

        let snapshot = await useCase.execute(deviceId: "device-1", now: now)

        #expect(snapshot.latest == nil)
        #expect(snapshot.thirtyDayAverage == nil)
        #expect(snapshot.days.isEmpty)
        #expect(snapshot.deltaFromPreviousDay == nil)
    }
}
