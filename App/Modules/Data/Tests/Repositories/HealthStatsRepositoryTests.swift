import Foundation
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

    @Test
    func activitySampleHistoryIsAscendingAndRespectsSinceWindow() async throws {
        let service = try makeService()
        let base = Date(timeIntervalSince1970: 1_000_000)
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            try insertSample(db, device: device, timestamp: base.addingTimeInterval(120), steps: 30)
            try insertSample(db, device: device, timestamp: base.addingTimeInterval(-60), steps: 10)
            try insertSample(db, device: device, timestamp: base, steps: 20)
        }

        let history = await service.activitySampleHistory(deviceId: "device-1", since: base)

        #expect(history == [
            ActivitySamplePoint(timestamp: base, steps: 20),
            ActivitySamplePoint(timestamp: base.addingTimeInterval(120), steps: 30),
        ])
    }

    @Test
    func activitySampleHistorySumsSameTimestampRowsGBStyle() async throws {
        let service = try makeService()
        let base = Date(timeIntervalSince1970: 1_000_000)
        try await service.withDatabase { db in
            let device = try insertDevice(db, deviceId: "device-1")
            // Two rows share one timestamp (the schema permits duplicate
            // timestamps): their additive fields are summed GB-style.
            try insertSample(
                db, device: device, timestamp: base,
                steps: 100, calories: 10, activeCalories: 5,
                moderateMinutes: 10, vigorousMinutes: 2, distance: 500, ascent: 20
            )
            try insertSample(
                db, device: device, timestamp: base,
                steps: 250, calories: 30, activeCalories: 12,
                moderateMinutes: 25, vigorousMinutes: 5, distance: 900, ascent: 45
            )
            // A single-row timestamp passes through unchanged.
            try insertSample(db, device: device, timestamp: base.addingTimeInterval(60), steps: 50)
        }

        let history = await service.activitySampleHistory(deviceId: "device-1", since: base)

        #expect(history == [
            ActivitySamplePoint(
                timestamp: base,
                steps: 350, calories: 40, activeCalories: 17,
                moderateMinutes: 35, vigorousMinutes: 7, distance: 1_400, ascent: 65
            ),
            ActivitySamplePoint(timestamp: base.addingTimeInterval(60), steps: 50),
        ])
    }

    @Test
    func activitySampleHistorySumsToTheDailyTotalsPerDay() async throws {
        // Both queries sum the same stored samples, so a day's summed raw
        // samples equal the day's daily total (the graph month bucket and
        // the hero read the same quantity).
        let service = try makeService()
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_000_000))
        try await service.withDatabase { db in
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
        }

        let history = await service.activitySampleHistory(deviceId: "device-1", since: day)
        let totals = await service.dailyActivityTotals(deviceId: "device-1", since: day)

        #expect(totals.count == 1)
        #expect(totals[0].steps == history.compactMap(\.steps).reduce(0, +))
        #expect(totals[0].calories == history.compactMap(\.calories).reduce(0.0, +))
        #expect(totals[0].activeCalories == Double(history.compactMap(\.activeCalories).reduce(0, +)))
        #expect(totals[0].moderateMinutes == history.compactMap(\.moderateMinutes).reduce(0, +))
        #expect(totals[0].vigorousMinutes == history.compactMap(\.vigorousMinutes).reduce(0, +))
        #expect(totals[0].distance == history.compactMap(\.distance).reduce(0.0, +))
        #expect(totals[0].ascent == history.compactMap(\.ascent).reduce(0.0, +))
    }

    @Test
    func dailyTotalsSumIntervalSamplesPerDay() async throws {
        let service = try makeService()
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_000_000))
        let nextDay = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        try await service.withDatabase { db in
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

        let totals = await service.dailyActivityTotals(deviceId: "device-1", since: day)

        #expect(totals.count == 2)
        #expect(totals[0] == DailyActivityTotal(
            date: day, steps: 350, calories: 40, activeCalories: 17,
            moderateMinutes: 35, vigorousMinutes: 7, distance: 1_400, ascent: 65
        ))
        #expect(totals[1] == DailyActivityTotal(
            date: nextDay, steps: 50, calories: 5, activeCalories: 3,
            moderateMinutes: 4, vigorousMinutes: 1, distance: 200, ascent: 10
        ))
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

    @Test
    func unknownDeviceReturnsEmptyResults() async throws {
        let service = try makeService()

        let point = await service.latestHeartRate(deviceId: "unknown")
        let history = await service.heartRateHistory(deviceId: "unknown", since: Date())
        let samples = await service.activitySampleHistory(deviceId: "unknown", since: Date())
        let totals = await service.dailyActivityTotals(deviceId: "unknown", since: Date())
        let sleep = await service.sleepSessionTotals(deviceId: "unknown", since: Date())
        let hrv = await service.hrvPoints(deviceId: "unknown", since: Date())

        #expect(point == nil)
        #expect(history.isEmpty)
        #expect(samples.isEmpty)
        #expect(totals.isEmpty)
        #expect(sleep.isEmpty)
        #expect(hrv.isEmpty)
    }
}
