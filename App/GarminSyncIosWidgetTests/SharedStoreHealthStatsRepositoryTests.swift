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
        let queue = try PersistenceDatabase.makeQueue()
        try queue.write(seed)
        return SharedStoreHealthStatsRepository(queue: queue)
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

    @Test
    func activitySampleHistorySumsSameTimestampRowsGBStyle() async throws {
        let base = Date(timeIntervalSince1970: 1_000_000)
        let repo = try withSeededQueue { db in
            let device = try insertDevice(db, deviceId: "device-1")
            // Mirrors the app repository's read-time GB-style construction:
            // same-timestamp rows are merged by summing the additive fields.
            try insertSample(db, device: device, timestamp: base, steps: 100, calories: 10)
            try insertSample(db, device: device, timestamp: base, steps: 250, calories: 30)
            try insertSample(db, device: device, timestamp: base.addingTimeInterval(60), steps: 50)
        }

        let history = await repo.activitySampleHistory(deviceId: "device-1", since: base)

        #expect(history == [
            ActivitySamplePoint(timestamp: base, steps: 350, calories: 40),
            ActivitySamplePoint(timestamp: base.addingTimeInterval(60), steps: 50),
        ])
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

    @Test
    func unknownDeviceReturnsEmptyResults() async throws {
        let repo = try makeRepository()

        let point = await repo.latestHeartRate(deviceId: "unknown")
        let history = await repo.heartRateHistory(deviceId: "unknown", since: Date())
        let totals = await repo.dailyActivityTotals(deviceId: "unknown", since: Date())
        let sleep = await repo.sleepSessionTotals(deviceId: "unknown", since: Date())
        let hrv = await repo.hrvPoints(deviceId: "unknown", since: Date())

        #expect(point == nil)
        #expect(history.isEmpty)
        #expect(totals.isEmpty)
        #expect(sleep.isEmpty)
        #expect(hrv.isEmpty)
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
