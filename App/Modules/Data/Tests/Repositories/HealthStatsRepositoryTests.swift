import Foundation
import GarminEntities
import Persistence
import SQLiteData
import Testing
@testable import Data
@testable import Domain
@testable import GarminCore

/// The persistence owner is an actor: the tests seed rows through
/// `withDatabase`, which runs the inserts in a transaction on the actor and
/// returns only `Sendable` values — the database queue never leaves it.
struct HealthStatsRepositoryTests {
    private func makeService() throws -> SyncPersistenceService {
        try SyncPersistenceService(database: PersistenceDatabase.makeQueue())
    }

    private func insertDevice(_ db: Database, deviceId: String) throws -> Device {
        let device = Device(deviceId: deviceId, name: "Watch \(deviceId)")
        try Device.insert { device }.execute(db)
        return device
    }

    private func insertSample(
        _ db: Database,
        device: Device,
        timestamp: Date,
        activityType: Int? = nil,
        heartRate: Int? = nil,
        steps: Int? = nil,
        calories: Double? = nil,
        activeCalories: Int? = nil,
        moderateMinutes: Int? = nil,
        vigorousMinutes: Int? = nil,
        distance: Double? = nil,
        ascent: Double? = nil
    ) throws {
        try ActivitySample.insert {
            ActivitySample(
                timestamp: timestamp,
                activityType: activityType,
                heartRate: heartRate,
                calories: calories,
                activeCalories: activeCalories,
                steps: steps,
                distance: distance,
                ascent: ascent,
                moderateActivityMinutes: moderateMinutes,
                vigorousActivityMinutes: vigorousMinutes,
                deviceID: device.id
            )
        }
        .execute(db)
    }

    private func insertRecord(
        _ db: Database,
        device: Device?,
        timestamp: Date,
        heartRate: Int? = nil
    ) throws {
        try ActivityRecord.insert {
            ActivityRecord(timestamp: timestamp, heartRate: heartRate, deviceID: device?.id)
        }
        .execute(db)
    }

    private func insertSleepSession(
        _ db: Database,
        device: Device,
        startDate: Date,
        deepDuration: TimeInterval = 0,
        lightDuration: TimeInterval = 0,
        remDuration: TimeInterval = 0,
        awakeDuration: TimeInterval = 0,
        overallScore: Int? = nil
    ) throws {
        try SleepSession.insert {
            SleepSession(
                startDate: startDate,
                deepDuration: deepDuration,
                lightDuration: lightDuration,
                remDuration: remDuration,
                awakeDuration: awakeDuration,
                overallScore: overallScore,
                deviceID: device.id
            )
        }
        .execute(db)
    }

    private func insertHrvSample(
        _ db: Database,
        device: Device,
        timestamp: Date,
        value: Double
    ) throws {
        try HrvSample.insert { HrvSample(timestamp: timestamp, value: value, deviceID: device.id) }
            .execute(db)
    }

    private func insertHrvSummary(
        _ db: Database,
        device: Device,
        date: Date,
        lastNightAverage: Double? = nil
    ) throws {
        try HrvSummaryEntry.insert {
            HrvSummaryEntry(date: date, lastNightAverage: lastNightAverage, deviceID: device.id)
        }
        .execute(db)
    }

    private func insertRestingHeartRate(
        _ db: Database,
        device: Device,
        date: Date,
        restingHeartRate: Int? = nil,
        currentDayRestingHeartRate: Int? = nil
    ) throws {
        try RestingHeartRateEntry.insert {
            RestingHeartRateEntry(
                date: date,
                restingHeartRate: restingHeartRate,
                currentDayRestingHeartRate: currentDayRestingHeartRate,
                deviceID: device.id
            )
        }
        .execute(db)
    }

    private func insertGoal(
        _ db: Database,
        device: Device,
        type: GoalEntry.GoalType,
        value: Double? = nil,
        targetValue: Double? = nil,
        recurrence: Int? = nil,
        enabled: Bool? = nil
    ) throws {
        try GoalEntry.insert {
            GoalEntry(
                type: type,
                value: value,
                targetValue: targetValue,
                recurrence: recurrence,
                enabled: enabled,
                deviceID: device.id
            )
        }
        .execute(db)
    }

    @Test
    func sleepSessionTotalsConvertDurationsToMinutesAndSortAscending() async throws {
        let service = try makeService()
        let base = Date(timeIntervalSince1970: 1_000_000)
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertSleepSession(
                db, device: device, startDate: base.addingTimeInterval(7_200),
                deepDuration: 3_600, lightDuration: 1_800, remDuration: 600, awakeDuration: 300,
                overallScore: 80
            )
            try insertSleepSession(
                db, device: device, startDate: base.addingTimeInterval(3_600),
                deepDuration: 7_200, lightDuration: 3_600, remDuration: 1_200
            )
        }

        let totals = await service.sleepSessionTotals(deviceId: "device-1", since: base)

        #expect(totals.count == 2)
        #expect(totals[0] == SleepSessionTotal(
            startDate: base.addingTimeInterval(3_600),
            deepMinutes: 120,
            lightMinutes: 60,
            remMinutes: 20
        ))
        #expect(totals[1] == SleepSessionTotal(
            startDate: base.addingTimeInterval(7_200),
            deepMinutes: 60,
            lightMinutes: 30,
            remMinutes: 10,
            awakeMinutes: 5,
            overallScore: 80
        ))
    }

    @Test
    func sleepSessionTotalsRespectSinceWindow() async throws {
        let service = try makeService()
        let base = Date(timeIntervalSince1970: 1_000_000)
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertSleepSession(db, device: device, startDate: base.addingTimeInterval(-60), deepDuration: 600)
            try insertSleepSession(db, device: device, startDate: base, deepDuration: 1_200)
        }

        let totals = await service.sleepSessionTotals(deviceId: "device-1", since: base)

        #expect(totals == [SleepSessionTotal(startDate: base, deepMinutes: 20)])
    }

    @Test
    func hrvPointsAreAscending() async throws {
        let service = try makeService()
        let base = Date(timeIntervalSince1970: 1_000_000)
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertHrvSample(db, device: device, timestamp: base.addingTimeInterval(120), value: 55)
            try insertHrvSample(db, device: device, timestamp: base.addingTimeInterval(60), value: 48)
        }

        let points = await service.hrvPoints(deviceId: "device-1", since: base)

        #expect(points == [
            HrvPoint(timestamp: base.addingTimeInterval(60), value: 48),
            HrvPoint(timestamp: base.addingTimeInterval(120), value: 55),
        ])
    }

    @Test
    func hrvPointsRespectSinceWindow() async throws {
        let service = try makeService()
        let base = Date(timeIntervalSince1970: 1_000_000)
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertHrvSample(db, device: device, timestamp: base.addingTimeInterval(-60), value: 40)
            try insertHrvSample(db, device: device, timestamp: base, value: 50)
        }

        let points = await service.hrvPoints(deviceId: "device-1", since: base)

        #expect(points == [HrvPoint(timestamp: base, value: 50)])
    }

    @Test
    func latestHeartRateSkipsSamplesWithoutValue() async throws {
        let service = try makeService()
        let older = Date(timeIntervalSince1970: 1_000_000)
        let newer = older.addingTimeInterval(60)
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertSample(db, device: device, timestamp: older, heartRate: 100)
            try insertSample(db, device: device, timestamp: newer)
        }

        let point = await service.latestHeartRate(deviceId: "device-1")

        #expect(point == HeartRatePoint(timestamp: older, heartRate: 100))
    }

    @Test
    func latestHeartRateReturnsNewestSample() async throws {
        let service = try makeService()
        let older = Date(timeIntervalSince1970: 1_000_000)
        let newer = older.addingTimeInterval(60)
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertSample(db, device: device, timestamp: older, heartRate: 100)
            try insertSample(db, device: device, timestamp: newer, heartRate: 140)
        }

        let point = await service.latestHeartRate(deviceId: "device-1")

        #expect(point == HeartRatePoint(timestamp: newer, heartRate: 140))
    }

    @Test
    func heartRateHistoryIsAscendingAndSkipsNilValues() async throws {
        let service = try makeService()
        let base = Date(timeIntervalSince1970: 1_000_000)
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertSample(db, device: device, timestamp: base.addingTimeInterval(120), heartRate: 130)
            try insertSample(db, device: device, timestamp: base.addingTimeInterval(60), heartRate: 120)
            try insertSample(db, device: device, timestamp: base.addingTimeInterval(180))
        }

        let history = await service.heartRateHistory(deviceId: "device-1", since: base)

        #expect(history == [
            HeartRatePoint(timestamp: base.addingTimeInterval(60), heartRate: 120),
            HeartRatePoint(timestamp: base.addingTimeInterval(120), heartRate: 130),
        ])
    }

    @Test
    func heartRateHistoryRespectsSinceWindow() async throws {
        let service = try makeService()
        let base = Date(timeIntervalSince1970: 1_000_000)
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertSample(db, device: device, timestamp: base.addingTimeInterval(-60), heartRate: 110)
            try insertSample(db, device: device, timestamp: base, heartRate: 120)
        }

        let history = await service.heartRateHistory(deviceId: "device-1", since: base)

        #expect(history == [HeartRatePoint(timestamp: base, heartRate: 120)])
    }

    // MARK: - Unified heart-rate reads (monitoring samples + workout records)

    @Test
    func heartRateHistoryReturnsWorkoutRecordPointsForWorkoutOnlyDay() async throws {
        let service = try makeService()
        let base = Date(timeIntervalSince1970: 1_000_000)
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            // A workout-only day: per-second HR records up to 140 bpm and
            // zero monitoring samples.
            try insertRecord(db, device: device, timestamp: base.addingTimeInterval(60), heartRate: 130)
            try insertRecord(db, device: device, timestamp: base.addingTimeInterval(120), heartRate: 140)
            try insertRecord(db, device: device, timestamp: base.addingTimeInterval(180))
        }

        let history = await service.heartRateHistory(deviceId: "device-1", since: base)

        #expect(history == [
            HeartRatePoint(timestamp: base.addingTimeInterval(60), heartRate: 130),
            HeartRatePoint(timestamp: base.addingTimeInterval(120), heartRate: 140),
        ])
    }

    @Test
    func heartRateHistoryMaxReflectsWorkoutEffortOnMixedDay() async throws {
        let service = try makeService()
        let base = Date(timeIntervalSince1970: 1_000_000)
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            // Monitoring samples top out at 101 bpm; the workout records
            // reach 140 bpm. The merged history is sorted ascending across
            // both sources and its max is the workout's 140.
            try insertSample(db, device: device, timestamp: base.addingTimeInterval(60), heartRate: 101)
            try insertSample(db, device: device, timestamp: base.addingTimeInterval(90), heartRate: 98)
            try insertRecord(db, device: device, timestamp: base.addingTimeInterval(120), heartRate: 140)
            try insertRecord(db, device: device, timestamp: base.addingTimeInterval(150), heartRate: 135)
        }

        let history = await service.heartRateHistory(deviceId: "device-1", since: base)

        #expect(history == [
            HeartRatePoint(timestamp: base.addingTimeInterval(60), heartRate: 101),
            HeartRatePoint(timestamp: base.addingTimeInterval(90), heartRate: 98),
            HeartRatePoint(timestamp: base.addingTimeInterval(120), heartRate: 140),
            HeartRatePoint(timestamp: base.addingTimeInterval(150), heartRate: 135),
        ])
        #expect(history.map(\.heartRate).max() == 140)
    }

    @Test
    func latestHeartRateReturnsNewerWorkoutRecord() async throws {
        let service = try makeService()
        let older = Date(timeIntervalSince1970: 1_000_000)
        let newer = older.addingTimeInterval(60)
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertSample(db, device: device, timestamp: older, heartRate: 100)
            try insertRecord(db, device: device, timestamp: newer, heartRate: 140)
        }

        let point = await service.latestHeartRate(deviceId: "device-1")

        #expect(point == HeartRatePoint(timestamp: newer, heartRate: 140))
    }

    @Test
    func latestHeartRateReturnsNewerMonitoringSample() async throws {
        let service = try makeService()
        let older = Date(timeIntervalSince1970: 1_000_000)
        let newer = older.addingTimeInterval(60)
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertRecord(db, device: device, timestamp: older, heartRate: 140)
            try insertSample(db, device: device, timestamp: newer, heartRate: 100)
        }

        let point = await service.latestHeartRate(deviceId: "device-1")

        #expect(point == HeartRatePoint(timestamp: newer, heartRate: 100))
    }

    @Test
    func heartRateHistoryAppliesSincePerSourceAndExcludesStandaloneRows() async throws {
        let service = try makeService()
        let base = Date(timeIntervalSince1970: 1_000_000)
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            // Before the window in both sources: excluded.
            try insertSample(db, device: device, timestamp: base.addingTimeInterval(-60), heartRate: 90)
            try insertRecord(db, device: device, timestamp: base.addingTimeInterval(-30), heartRate: 130)
            // Inside the window in both sources: included.
            try insertSample(db, device: device, timestamp: base, heartRate: 100)
            try insertRecord(db, device: device, timestamp: base.addingTimeInterval(30), heartRate: 140)
            // Standalone (deviceID NULL) rows stay excluded from both sources.
            try ActivitySample.insert {
                ActivitySample(timestamp: base.addingTimeInterval(60), heartRate: 150)
            }
            .execute(db)
            try ActivityRecord.insert {
                ActivityRecord(timestamp: base.addingTimeInterval(90), heartRate: 150)
            }
            .execute(db)
        }

        let history = await service.heartRateHistory(deviceId: "device-1", since: base)

        #expect(history == [
            HeartRatePoint(timestamp: base, heartRate: 100),
            HeartRatePoint(timestamp: base.addingTimeInterval(30), heartRate: 140),
        ])
    }

    @Test
    func dailyTotalsTakeDayMaxOfCumulativeSamples() async throws {
        let service = try makeService()
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_000_000))
        let nextDay = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            // Cumulative per-day counters: the day's total is the day's
            // max (the last cumulative value), never the sum (350).
            try insertSample(
                db, device: device, timestamp: day.addingTimeInterval(3_600),
                steps: 100, calories: 10, activeCalories: 5, moderateMinutes: 10,
                vigorousMinutes: 2, distance: 500, ascent: 20
            )
            try insertSample(
                db, device: device, timestamp: day.addingTimeInterval(7_200),
                steps: 250, calories: 30, activeCalories: 12, moderateMinutes: 25,
                vigorousMinutes: 5, distance: 900, ascent: 45
            )
            try insertSample(
                db, device: device, timestamp: nextDay.addingTimeInterval(3_600),
                steps: 50, calories: 5, activeCalories: 3, moderateMinutes: 4,
                vigorousMinutes: 1, distance: 200, ascent: 10
            )
        }

        let totals = await service.dailyActivityTotals(deviceId: "device-1", since: day)

        #expect(totals.count == 2)
        #expect(totals[0] == DailyActivityTotal(
            date: day, steps: 250, calories: 30, activeCalories: 12,
            moderateMinutes: 25, vigorousMinutes: 5, distance: 900, ascent: 45
        ))
        #expect(totals[1] == DailyActivityTotal(
            date: nextDay, steps: 50, calories: 5, activeCalories: 3,
            moderateMinutes: 4, vigorousMinutes: 1, distance: 200, ascent: 10
        ))
    }

    @Test
    func dailyTotalsOnFixtureLikeDayReturn2830NotTheRawSum() async throws {
        let service = try makeService()
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_000_000))
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            // The anonymized_WELLNESS fixture day, simplified: bucket 6
            // rises cumulatively to 2729, bucket 1 reports 101, bucket 0
            // carries zero-cycle records. The raw steps sum to 312704;
            // the true day total is 2729 + 101 = 2830.
            try insertSample(db, device: device, timestamp: day.addingTimeInterval(9 * 3600), activityType: 0, steps: 0)
            try insertSample(
                db,
                device: device,
                timestamp: day.addingTimeInterval(9 * 3600),
                activityType: 6,
                steps: 336
            )
            try insertSample(
                db,
                device: device,
                timestamp: day.addingTimeInterval(9 * 3600 + 1800),
                activityType: 6,
                steps: 490
            )
            try insertSample(
                db,
                device: device,
                timestamp: day.addingTimeInterval(10 * 3600 + 1140),
                activityType: 1,
                steps: 101
            )
            try insertSample(
                db,
                device: device,
                timestamp: day.addingTimeInterval(12 * 3600 + 3300),
                activityType: 6,
                steps: 2729
            )
            try insertSample(
                db,
                device: device,
                timestamp: day.addingTimeInterval(13 * 3600 + 360),
                activityType: 0,
                steps: 0
            )
            try insertSample(
                db,
                device: device,
                timestamp: day.addingTimeInterval(13 * 3600 + 360),
                activityType: 6,
                steps: 2729
            )
            try insertSample(
                db,
                device: device,
                timestamp: day.addingTimeInterval(13 * 3600 + 360),
                activityType: 1,
                steps: 101
            )
        }

        let totals = await service.dailyActivityTotals(deviceId: "device-1", since: day)

        #expect(totals.count == 1)
        let total = try #require(totals.first)
        #expect(total.steps == 2830)
        #expect(total.steps != 312704)
    }

    @Test
    func dailyTotalsLeaveFieldsWithoutValuesNil() async throws {
        let service = try makeService()
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_000_000))
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertSample(db, device: device, timestamp: day.addingTimeInterval(3_600), steps: 100)
            try insertSample(db, device: device, timestamp: day.addingTimeInterval(7_200), calories: 10)
        }

        let totals = await service.dailyActivityTotals(deviceId: "device-1", since: day)

        #expect(totals == [DailyActivityTotal(
            date: day, steps: 100, calories: 10, activeCalories: nil,
            moderateMinutes: nil, vigorousMinutes: nil, distance: nil, ascent: nil
        )])
    }

    // MARK: - activitySampleHistory (derived cumulative points)

    @Test
    func activitySampleHistoryDerivesCrossBucketSumsPerTimestamp() async throws {
        let service = try makeService()
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_000_000))
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            // Same-timestamp records from different activity buckets
            // coexist as separate raw rows and derive one summed point.
            try insertSample(
                db,
                device: device,
                timestamp: day.addingTimeInterval(13 * 3600 + 360),
                activityType: 6,
                steps: 2729
            )
            try insertSample(
                db,
                device: device,
                timestamp: day.addingTimeInterval(13 * 3600 + 360),
                activityType: 1,
                steps: 101
            )
            try insertSample(
                db,
                device: device,
                timestamp: day.addingTimeInterval(14 * 3600),
                activityType: 6,
                steps: 2800
            )
        }

        let history = await service.activitySampleHistory(deviceId: "device-1", since: day)

        #expect(history.count == 2)
        #expect(history[0].timestamp == day.addingTimeInterval(13 * 3600 + 360))
        #expect(history[0].steps == 2830)
        #expect(history[1].timestamp == day.addingTimeInterval(14 * 3600))
        #expect(history[1].steps == 2800 + 101)
    }

    @Test
    func activitySampleHistorySkipsZeroOnlyTimestamps() async throws {
        let service = try makeService()
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_000_000))
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            // A zero-cycle record alone at 09:00 derives no point (gap);
            // the real value at 10:00 does.
            try insertSample(db, device: device, timestamp: day.addingTimeInterval(9 * 3600), activityType: 0, steps: 0)
            try insertSample(
                db,
                device: device,
                timestamp: day.addingTimeInterval(10 * 3600),
                activityType: 6,
                steps: 336
            )
        }

        let history = await service.activitySampleHistory(deviceId: "device-1", since: day)

        #expect(history.count == 1)
        #expect(history[0].timestamp == day.addingTimeInterval(10 * 3600))
        #expect(history[0].steps == 336)
    }

    @Test
    func activitySampleHistoryRespectsSinceWindowAndDevice() async throws {
        let service = try makeService()
        let base = Date(timeIntervalSince1970: 1_000_000)
        try await service.withDatabase { db in
            let deviceOne = try insertDevice(db, deviceId: "device-1")
            let deviceTwo = try insertDevice(db, deviceId: "device-2")
            try insertSample(db, device: deviceOne, timestamp: base.addingTimeInterval(-60), steps: 10)
            try insertSample(db, device: deviceOne, timestamp: base, steps: 20)
            try insertSample(db, device: deviceTwo, timestamp: base, steps: 30)
        }

        let history = await service.activitySampleHistory(deviceId: "device-1", since: base)

        #expect(history.count == 1)
        #expect(history[0].steps == 20)
    }

    @Test
    func queriesAreIsolatedPerDevice() async throws {
        let service = try makeService()
        let timestamp = Date(timeIntervalSince1970: 1_000_000)
        try await service.withDatabase { db in
            let deviceOne = try insertDevice(db, deviceId: "device-1")
            let deviceTwo = try insertDevice(db, deviceId: "device-2")
            try insertSample(
                db, device: deviceOne, timestamp: timestamp,
                heartRate: 100, steps: 10, activeCalories: 4, distance: 100
            )
            try insertSample(db, device: deviceTwo, timestamp: timestamp, heartRate: 200, steps: 20)
            try insertSleepSession(db, device: deviceOne, startDate: timestamp, deepDuration: 600)
            try insertSleepSession(db, device: deviceTwo, startDate: timestamp, deepDuration: 1_200)
            try insertHrvSample(db, device: deviceOne, timestamp: timestamp, value: 45)
            try insertHrvSample(db, device: deviceTwo, timestamp: timestamp, value: 60)
        }

        let point = await service.latestHeartRate(deviceId: "device-1")
        let history = await service.heartRateHistory(deviceId: "device-1", since: timestamp)
        let totals = await service.dailyActivityTotals(deviceId: "device-1", since: timestamp)
        let sleep = await service.sleepSessionTotals(deviceId: "device-1", since: timestamp)
        let hrv = await service.hrvPoints(deviceId: "device-1", since: timestamp)

        #expect(point == HeartRatePoint(timestamp: timestamp, heartRate: 100))
        #expect(history == [HeartRatePoint(timestamp: timestamp, heartRate: 100)])
        #expect(totals == [DailyActivityTotal(
            date: Calendar.current.startOfDay(for: timestamp),
            steps: 10,
            calories: nil,
            activeCalories: 4,
            distance: 100
        )])
        #expect(sleep == [SleepSessionTotal(startDate: timestamp, deepMinutes: 10)])
        #expect(hrv == [HrvPoint(timestamp: timestamp, value: 45)])
    }

    // MARK: - Watch-reported nightly entries (insights pipeline inputs)

    @Test
    func hrvSummaryEntriesAreAscendingSinceFilteredAndDeviceScoped() async throws {
        let service = try makeService()
        let repository: any HealthStatsRepository = service
        let base = Date(timeIntervalSince1970: 1_000_000)
        try await service.withDatabase { db in
            let deviceOne = try insertDevice(db, deviceId: "device-1")
            let deviceTwo = try insertDevice(db, deviceId: "device-2")
            try insertHrvSummary(db, device: deviceOne, date: base.addingTimeInterval(-60), lastNightAverage: 40)
            try insertHrvSummary(db, device: deviceOne, date: base.addingTimeInterval(120), lastNightAverage: 55)
            try insertHrvSummary(db, device: deviceOne, date: base.addingTimeInterval(60), lastNightAverage: 48)
            try insertHrvSummary(db, device: deviceOne, date: base.addingTimeInterval(180))
            try insertHrvSummary(db, device: deviceTwo, date: base.addingTimeInterval(60), lastNightAverage: 60)
        }

        let entries = await repository.hrvSummaryEntries(deviceId: "device-1", since: base)

        #expect(entries == [
            HrvSummaryPoint(date: base.addingTimeInterval(60), lastNightAverage: 48),
            HrvSummaryPoint(date: base.addingTimeInterval(120), lastNightAverage: 55),
            HrvSummaryPoint(date: base.addingTimeInterval(180), lastNightAverage: nil),
        ])
    }

    @Test
    func restingHeartRateEntriesAreAscendingSinceFilteredAndDeviceScoped() async throws {
        let service = try makeService()
        let repository: any HealthStatsRepository = service
        let base = Date(timeIntervalSince1970: 1_000_000)
        try await service.withDatabase { db in
            let deviceOne = try insertDevice(db, deviceId: "device-1")
            let deviceTwo = try insertDevice(db, deviceId: "device-2")
            try insertRestingHeartRate(
                db, device: deviceOne, date: base.addingTimeInterval(-60), restingHeartRate: 44
            )
            try insertRestingHeartRate(
                db, device: deviceOne, date: base.addingTimeInterval(120), restingHeartRate: 52
            )
            try insertRestingHeartRate(
                db, device: deviceOne, date: base.addingTimeInterval(60),
                restingHeartRate: 48, currentDayRestingHeartRate: 60
            )
            try insertRestingHeartRate(db, device: deviceTwo, date: base.addingTimeInterval(60), restingHeartRate: 70)
        }

        let entries = await repository.restingHeartRateEntries(deviceId: "device-1", since: base)

        #expect(entries == [
            MyDayStatsSnapshot.RestingHeartRateEntry(
                date: base.addingTimeInterval(60),
                restingHeartRate: 48,
                currentDayRestingHeartRate: 60
            ),
            MyDayStatsSnapshot.RestingHeartRateEntry(
                date: base.addingTimeInterval(120),
                restingHeartRate: 52
            ),
        ])
    }

    @Test
    func watchEntryFetchesReturnEmptyForUnknownDevice() async throws {
        let service = try makeService()
        let repository: any HealthStatsRepository = service

        let summaries = await repository.hrvSummaryEntries(deviceId: "unknown", since: Date())
        let restingRates = await repository.restingHeartRateEntries(deviceId: "unknown", since: Date())

        #expect(summaries.isEmpty)
        #expect(restingRates.isEmpty)
    }

    // MARK: - latestGoals (synced watch goals drive the daily gauges)

    @Test
    func latestGoalsReadsGoalAmountFromValue() async throws {
        let service = try makeService()
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertGoal(
                db, device: device, type: .steps, value: 10_000,
                recurrence: GoalEntry.dailyRecurrenceRawValue, enabled: true
            )
        }

        let goals = await service.latestGoals(deviceId: "device-1")

        #expect(goals == MyDayStatsSnapshot.Goals(stepsGoal: 10_000))
    }

    @Test
    func latestGoalsReadsGoalAmountFromTargetValue() async throws {
        let service = try makeService()
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertGoal(
                db, device: device, type: .steps, targetValue: 12_000,
                recurrence: GoalEntry.dailyRecurrenceRawValue, enabled: true
            )
        }

        let goals = await service.latestGoals(deviceId: "device-1")

        #expect(goals == MyDayStatsSnapshot.Goals(stepsGoal: 12_000))
    }

    @Test
    func latestGoalsReadsStepsAndCaloriesGoalsTogether() async throws {
        let service = try makeService()
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertGoal(
                db, device: device, type: .steps, targetValue: 12_000,
                recurrence: GoalEntry.dailyRecurrenceRawValue, enabled: true
            )
            try insertGoal(
                db, device: device, type: .calories, value: 650,
                recurrence: GoalEntry.dailyRecurrenceRawValue, enabled: true
            )
        }

        let goals = await service.latestGoals(deviceId: "device-1")

        #expect(goals == MyDayStatsSnapshot.Goals(stepsGoal: 12_000, activeEnergyGoal: 650))
    }

    @Test
    func latestGoalsIncludesGoalWhenEnabledFieldIsAbsent() async throws {
        let service = try makeService()
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertGoal(
                db, device: device, type: .steps, value: 8_000,
                recurrence: GoalEntry.dailyRecurrenceRawValue
            )
        }

        let goals = await service.latestGoals(deviceId: "device-1")

        #expect(goals == MyDayStatsSnapshot.Goals(stepsGoal: 8_000))
    }

    @Test
    func latestGoalsIncludesGoalWhenRecurrenceFieldIsAbsent() async throws {
        let service = try makeService()
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertGoal(db, device: device, type: .steps, value: 8_000, enabled: true)
        }

        let goals = await service.latestGoals(deviceId: "device-1")

        #expect(goals == MyDayStatsSnapshot.Goals(stepsGoal: 8_000))
    }

    @Test
    func latestGoalsExcludesExplicitlyDisabledGoal() async throws {
        let service = try makeService()
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertGoal(
                db, device: device, type: .steps, value: 8_000,
                recurrence: GoalEntry.dailyRecurrenceRawValue, enabled: false
            )
        }

        let goals = await service.latestGoals(deviceId: "device-1")

        #expect(goals == nil)
    }

    @Test
    func latestGoalsExcludesWeeklyRecurrenceGoal() async throws {
        let service = try makeService()
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertGoal(
                db, device: device, type: .steps, value: 8_000,
                recurrence: Int(FitGoalRecurrence.weekly.rawValue), enabled: true
            )
        }

        let goals = await service.latestGoals(deviceId: "device-1")

        #expect(goals == nil)
    }

    @Test
    func unknownDeviceReturnsEmptyResults() async throws {
        let service = try makeService()

        let point = await service.latestHeartRate(deviceId: "unknown")
        let history = await service.heartRateHistory(deviceId: "unknown", since: Date())
        let totals = await service.dailyActivityTotals(deviceId: "unknown", since: Date())
        let samples = await service.activitySampleHistory(deviceId: "unknown", since: Date())
        let sleep = await service.sleepSessionTotals(deviceId: "unknown", since: Date())
        let hrv = await service.hrvPoints(deviceId: "unknown", since: Date())

        #expect(point == nil)
        #expect(history.isEmpty)
        #expect(totals.isEmpty)
        #expect(samples.isEmpty)
        #expect(sleep.isEmpty)
        #expect(hrv.isEmpty)
    }
}
