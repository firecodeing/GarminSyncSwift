import Data
import Domain
import Foundation
import Persistence
import SQLiteData
import Testing

/// The widget-local repository's queries against an injected in-memory
/// queue, mirroring `HealthStatsRepositoryTests` for the app's
/// `SyncPersistenceService`. Seeding runs in a sync helper so the queue's
/// synchronous `write` is used.
struct SharedStoreHealthStatsRepositoryTests {
    private func makeRepository() throws -> SharedStoreHealthStatsRepository {
        SharedStoreHealthStatsRepository(queue: try PersistenceDatabase.makeQueue())
    }

    /// Creates an in-memory store, seeds it in a sync context, and returns
    /// the repository over it.
    private func withSeededQueue(
        _ seed: (Database) throws -> Void
    ) throws -> SharedStoreHealthStatsRepository {
        SharedStoreHealthStatsRepository(queue: try makeSeededQueue(seed))
    }

    /// Creates an in-memory store, seeds it with the queue's synchronous
    /// `write` (so async test contexts never resolve GRDB's async
    /// `write` overload), and returns the queue.
    private func makeSeededQueue(
        _ seed: (Database) throws -> Void
    ) throws -> DatabaseQueue {
        let queue = try PersistenceDatabase.makeQueue()
        try queue.write(seed)
        return queue
    }

    private func insertDevice(_ db: Database, deviceId: String, lastSyncDate: Date? = nil) throws -> Device {
        let device = Device(deviceId: deviceId, name: "Watch \(deviceId)", lastSyncDate: lastSyncDate)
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

    @Test
    func sleepSessionTotalsConvertDurationsToMinutesAndSortAscending() async throws {
        let base = Date(timeIntervalSince1970: 1_000_000)
        let repo = try withSeededQueue { db in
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

        let totals = await repo.sleepSessionTotals(deviceId: "device-1", since: base)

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
    func hrvPointsAreAscending() async throws {
        let base = Date(timeIntervalSince1970: 1_000_000)
        let repo = try withSeededQueue { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertHrvSample(db, device: device, timestamp: base.addingTimeInterval(120), value: 55)
            try insertHrvSample(db, device: device, timestamp: base.addingTimeInterval(60), value: 48)
        }

        let points = await repo.hrvPoints(deviceId: "device-1", since: base)

        #expect(points == [
            HrvPoint(timestamp: base.addingTimeInterval(60), value: 48),
            HrvPoint(timestamp: base.addingTimeInterval(120), value: 55),
        ])
    }

    @Test
    func latestHeartRateSkipsSamplesWithoutValue() async throws {
        let older = Date(timeIntervalSince1970: 1_000_000)
        let newer = older.addingTimeInterval(60)
        let repo = try withSeededQueue { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertSample(db, device: device, timestamp: older, heartRate: 100)
            try insertSample(db, device: device, timestamp: newer)
        }

        let point = await repo.latestHeartRate(deviceId: "device-1")

        #expect(point == HeartRatePoint(timestamp: older, heartRate: 100))
    }

    @Test
    func heartRateHistoryIsAscendingAndRespectsSinceWindow() async throws {
        let base = Date(timeIntervalSince1970: 1_000_000)
        let repo = try withSeededQueue { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertSample(db, device: device, timestamp: base.addingTimeInterval(120), heartRate: 130)
            try insertSample(db, device: device, timestamp: base.addingTimeInterval(60), heartRate: 120)
            try insertSample(db, device: device, timestamp: base.addingTimeInterval(-60), heartRate: 110)
        }

        let history = await repo.heartRateHistory(deviceId: "device-1", since: base)

        #expect(history == [
            HeartRatePoint(timestamp: base.addingTimeInterval(60), heartRate: 120),
            HeartRatePoint(timestamp: base.addingTimeInterval(120), heartRate: 130),
        ])
    }

    // MARK: - Unified heart-rate reads (monitoring samples + workout records)

    @Test
    func heartRateHistoryReturnsWorkoutRecordPointsForWorkoutOnlyDay() async throws {
        let base = Date(timeIntervalSince1970: 1_000_000)
        let repo = try withSeededQueue { db in
            let device = try insertDevice(db, deviceId: "device-1")
            // A workout-only day: per-second HR records up to 140 bpm and
            // zero monitoring samples.
            try insertRecord(db, device: device, timestamp: base.addingTimeInterval(60), heartRate: 130)
            try insertRecord(db, device: device, timestamp: base.addingTimeInterval(120), heartRate: 140)
            try insertRecord(db, device: device, timestamp: base.addingTimeInterval(180))
        }

        let history = await repo.heartRateHistory(deviceId: "device-1", since: base)

        #expect(history == [
            HeartRatePoint(timestamp: base.addingTimeInterval(60), heartRate: 130),
            HeartRatePoint(timestamp: base.addingTimeInterval(120), heartRate: 140),
        ])
    }

    @Test
    func heartRateHistoryMaxReflectsWorkoutEffortOnMixedDay() async throws {
        let base = Date(timeIntervalSince1970: 1_000_000)
        let repo = try withSeededQueue { db in
            let device = try insertDevice(db, deviceId: "device-1")
            // Monitoring samples top out at 101 bpm; the workout records
            // reach 140 bpm. The merged history is sorted ascending across
            // both sources and its max is the workout's 140.
            try insertSample(db, device: device, timestamp: base.addingTimeInterval(60), heartRate: 101)
            try insertSample(db, device: device, timestamp: base.addingTimeInterval(90), heartRate: 98)
            try insertRecord(db, device: device, timestamp: base.addingTimeInterval(120), heartRate: 140)
            try insertRecord(db, device: device, timestamp: base.addingTimeInterval(150), heartRate: 135)
        }

        let history = await repo.heartRateHistory(deviceId: "device-1", since: base)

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
        let older = Date(timeIntervalSince1970: 1_000_000)
        let newer = older.addingTimeInterval(60)
        let repo = try withSeededQueue { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertSample(db, device: device, timestamp: older, heartRate: 100)
            try insertRecord(db, device: device, timestamp: newer, heartRate: 140)
        }

        let point = await repo.latestHeartRate(deviceId: "device-1")

        #expect(point == HeartRatePoint(timestamp: newer, heartRate: 140))
    }

    @Test
    func latestHeartRateReturnsNewerMonitoringSample() async throws {
        let older = Date(timeIntervalSince1970: 1_000_000)
        let newer = older.addingTimeInterval(60)
        let repo = try withSeededQueue { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertRecord(db, device: device, timestamp: older, heartRate: 140)
            try insertSample(db, device: device, timestamp: newer, heartRate: 100)
        }

        let point = await repo.latestHeartRate(deviceId: "device-1")

        #expect(point == HeartRatePoint(timestamp: newer, heartRate: 100))
    }

    @Test
    func heartRateHistoryAppliesSincePerSourceAndExcludesStandaloneRows() async throws {
        let base = Date(timeIntervalSince1970: 1_000_000)
        let repo = try withSeededQueue { db in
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

        let history = await repo.heartRateHistory(deviceId: "device-1", since: base)

        #expect(history == [
            HeartRatePoint(timestamp: base, heartRate: 100),
            HeartRatePoint(timestamp: base.addingTimeInterval(30), heartRate: 140),
        ])
    }

    @Test
    func widgetAndAppAgreeOnUnifiedHeartRateReads() async throws {
        // R4: for identical fixtures, the widget repository and the app
        // repository return the same unified HR points from both sources.
        let base = Date(timeIntervalSince1970: 1_000_000)
        let queue = try makeSeededQueue { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertSample(db, device: device, timestamp: base.addingTimeInterval(60), heartRate: 101)
            try insertRecord(db, device: device, timestamp: base.addingTimeInterval(120), heartRate: 140)
        }
        let widgetRepo = SharedStoreHealthStatsRepository(queue: queue)
        let appRepo = try SyncPersistenceService(database: queue)

        let widgetHistory = await widgetRepo.heartRateHistory(deviceId: "device-1", since: base)
        let appHistory = await appRepo.heartRateHistory(deviceId: "device-1", since: base)
        #expect(widgetHistory == appHistory)
        #expect(appHistory.map(\.heartRate).max() == 140)

        let widgetLatest = await widgetRepo.latestHeartRate(deviceId: "device-1")
        let appLatest = await appRepo.latestHeartRate(deviceId: "device-1")
        #expect(widgetLatest == appLatest)
        #expect(appLatest == HeartRatePoint(timestamp: base.addingTimeInterval(120), heartRate: 140))
    }

    @Test
    func dailyTotalsTakeDayMaximumCumulativeValue() async throws {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_000_000))
        let nextDay = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        let repo = try withSeededQueue { db in
            let device = try insertDevice(db, deviceId: "device-1")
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

        let totals = await repo.dailyActivityTotals(deviceId: "device-1", since: day)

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
    func widgetAndAppDerivationsAgreeOnIdenticalRows() async throws {
        // AC6 parity: the widget's repository and the app's repository run
        // the SAME shared derivation on identical rows, so their daily
        // totals and derived histories can never diverge. The seeded rows
        // mimic the fixture day: cumulative per-bucket counters, a
        // same-timestamp multi-bucket record set and zero-cycle records.
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_000_000))
        let queue = try seedFixtureDayQueue(day: day)
        let widgetRepo = SharedStoreHealthStatsRepository(queue: queue)
        let appRepo = try SyncPersistenceService(database: queue)

        let widgetTotals = await widgetRepo.dailyActivityTotals(deviceId: "device-1", since: day)
        let appTotals = await appRepo.dailyActivityTotals(deviceId: "device-1", since: day)
        #expect(widgetTotals == appTotals)
        #expect(appTotals.count == 1)
        #expect(try #require(appTotals.first).steps == 2830)

        let widgetHistory = await widgetRepo.activitySampleHistory(deviceId: "device-1", since: day)
        let appHistory = await appRepo.activitySampleHistory(deviceId: "device-1", since: day)
        #expect(widgetHistory == appHistory)
        #expect(appHistory.last?.steps == 2830)
    }

    /// An in-memory store seeded with the fixture-like day (cumulative
    /// per-bucket counters, a same-timestamp multi-bucket record set and
    /// zero-cycle records). Seeding runs in a sync context so the queue's
    /// synchronous `write` is used.
    private func seedFixtureDayQueue(day: Date) throws -> DatabaseQueue {
        let queue = try PersistenceDatabase.makeQueue()
        try queue.write { db in
            let device = try insertDevice(db, deviceId: "device-1")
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
        return queue
    }

    @Test
    func activitySampleHistoryDerivesCumulativePoints() async throws {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_000_000))
        let repo = try withSeededQueue { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertSample(db, device: device, timestamp: day.addingTimeInterval(9 * 3600), activityType: 0, steps: 0)
            try insertSample(
                db,
                device: device,
                timestamp: day.addingTimeInterval(10 * 3600),
                activityType: 6,
                steps: 336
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

        let history = await repo.activitySampleHistory(deviceId: "device-1", since: day)

        // The zero-cycle-only 09:00 timestamp derives no point (gap); the
        // 13:06 point sums the two buckets: 2729 + 101.
        #expect(history.count == 2)
        #expect(history[0].timestamp == day.addingTimeInterval(10 * 3600))
        #expect(history[0].steps == 336)
        #expect(history[1].timestamp == day.addingTimeInterval(13 * 3600 + 360))
        #expect(history[1].steps == 2830)
    }

    @Test
    func queriesAreIsolatedPerDevice() async throws {
        let timestamp = Date(timeIntervalSince1970: 1_000_000)
        let repo = try withSeededQueue { db in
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

        let point = await repo.latestHeartRate(deviceId: "device-1")
        let history = await repo.heartRateHistory(deviceId: "device-1", since: timestamp)
        let totals = await repo.dailyActivityTotals(deviceId: "device-1", since: timestamp)
        let sleep = await repo.sleepSessionTotals(deviceId: "device-1", since: timestamp)
        let hrv = await repo.hrvPoints(deviceId: "device-1", since: timestamp)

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
        let base = Date(timeIntervalSince1970: 1_000_000)
        let repo = try withSeededQueue { db in
            let deviceOne = try insertDevice(db, deviceId: "device-1")
            let deviceTwo = try insertDevice(db, deviceId: "device-2")
            try insertHrvSummary(db, device: deviceOne, date: base.addingTimeInterval(-60), lastNightAverage: 40)
            try insertHrvSummary(db, device: deviceOne, date: base.addingTimeInterval(120), lastNightAverage: 55)
            try insertHrvSummary(db, device: deviceOne, date: base.addingTimeInterval(60), lastNightAverage: 48)
            try insertHrvSummary(db, device: deviceOne, date: base.addingTimeInterval(180))
            try insertHrvSummary(db, device: deviceTwo, date: base.addingTimeInterval(60), lastNightAverage: 60)
        }

        let entries = await repo.hrvSummaryEntries(deviceId: "device-1", since: base)

        #expect(entries == [
            HrvSummaryPoint(date: base.addingTimeInterval(60), lastNightAverage: 48),
            HrvSummaryPoint(date: base.addingTimeInterval(120), lastNightAverage: 55),
            HrvSummaryPoint(date: base.addingTimeInterval(180), lastNightAverage: nil),
        ])
    }

    @Test
    func restingHeartRateEntriesAreAscendingSinceFilteredAndDeviceScoped() async throws {
        let base = Date(timeIntervalSince1970: 1_000_000)
        let repo = try withSeededQueue { db in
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

        let entries = await repo.restingHeartRateEntries(deviceId: "device-1", since: base)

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
    func unknownDeviceReturnsEmptyResults() async throws {
        let repo = try makeRepository()

        let point = await repo.latestHeartRate(deviceId: "unknown")
        let history = await repo.heartRateHistory(deviceId: "unknown", since: Date())
        let totals = await repo.dailyActivityTotals(deviceId: "unknown", since: Date())
        let samples = await repo.activitySampleHistory(deviceId: "unknown", since: Date())
        let sleep = await repo.sleepSessionTotals(deviceId: "unknown", since: Date())
        let hrv = await repo.hrvPoints(deviceId: "unknown", since: Date())
        let summaries = await repo.hrvSummaryEntries(deviceId: "unknown", since: Date())
        let restingRates = await repo.restingHeartRateEntries(deviceId: "unknown", since: Date())

        #expect(point == nil)
        #expect(history.isEmpty)
        #expect(totals.isEmpty)
        #expect(samples.isEmpty)
        #expect(sleep.isEmpty)
        #expect(hrv.isEmpty)
        #expect(summaries.isEmpty)
        #expect(restingRates.isEmpty)
    }

    @Test
    func latestDeviceIdPicksMostRecentSync() async throws {
        let older = Date(timeIntervalSince1970: 1_000_000)
        let newer = older.addingTimeInterval(3_600)
        let repo = try withSeededQueue { db in
            _ = try insertDevice(db, deviceId: "device-1", lastSyncDate: older)
            _ = try insertDevice(db, deviceId: "device-2", lastSyncDate: newer)
        }

        #expect(await repo.latestDeviceId() == "device-2")
    }

    @Test
    func latestDeviceIdIsNilWithoutDeviceRows() async throws {
        let repo = try makeRepository()

        #expect(await repo.latestDeviceId() == nil)
    }
}
