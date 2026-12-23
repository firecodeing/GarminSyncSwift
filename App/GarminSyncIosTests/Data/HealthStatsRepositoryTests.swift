@testable import Domain
#if canImport(SwiftData)
import Foundation
import Persistence
import SwiftData
import Testing
@testable import Data
@testable import GarminCore

/// The persistence owner is an actor: the tests seed rows through
/// `withModelContext`, which runs the inserts and the save on the actor and
/// returns only `Sendable` values — the `ModelContext` never leaves it.
struct HealthStatsRepositoryTests {
    private func makeService() -> SyncPersistenceService {
        SyncPersistenceService(configuration: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    private func insertDevice(_ context: ModelContext, deviceId: String) -> Device {
        let device = Device(deviceId: deviceId, name: "Watch \(deviceId)")
        context.insert(device)
        return device
    }

    private func insertSample(
        _ context: ModelContext,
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
    ) {
        context.insert(ActivitySample(
            timestamp: timestamp,
            heartRate: heartRate,
            calories: calories,
            activeCalories: activeCalories,
            steps: steps,
            distance: distance,
            ascent: ascent,
            moderateActivityMinutes: moderateMinutes,
            vigorousActivityMinutes: vigorousMinutes,
            device: device
        ))
    }

    private func insertSleepSession(
        _ context: ModelContext,
        device: Device,
        startDate: Date,
        deepDuration: TimeInterval = 0,
        lightDuration: TimeInterval = 0,
        remDuration: TimeInterval = 0,
        awakeDuration: TimeInterval = 0,
        overallScore: Int? = nil
    ) {
        context.insert(SleepSession(
            startDate: startDate,
            deepDuration: deepDuration,
            lightDuration: lightDuration,
            remDuration: remDuration,
            awakeDuration: awakeDuration,
            overallScore: overallScore,
            device: device
        ))
    }

    private func insertHrvSample(
        _ context: ModelContext,
        device: Device,
        timestamp: Date,
        value: Double?
    ) {
        context.insert(HrvSample(timestamp: timestamp, value: value, device: device))
    }

    @Test
    func sleepSessionTotalsConvertDurationsToMinutesAndSortAscending() async throws {
        let service = makeService()
        let base = Date(timeIntervalSince1970: 1_000_000)
        try await service.withModelContext { context in
            let device = insertDevice(context, deviceId: "device-1")
            insertSleepSession(
                context, device: device, startDate: base.addingTimeInterval(7_200),
                deepDuration: 3_600, lightDuration: 1_800, remDuration: 600, awakeDuration: 300,
                overallScore: 80
            )
            insertSleepSession(
                context, device: device, startDate: base.addingTimeInterval(3_600),
                deepDuration: 7_200, lightDuration: 3_600, remDuration: 1_200
            )
            try context.save()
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
        let service = makeService()
        let base = Date(timeIntervalSince1970: 1_000_000)
        try await service.withModelContext { context in
            let device = insertDevice(context, deviceId: "device-1")
            insertSleepSession(context, device: device, startDate: base.addingTimeInterval(-60), deepDuration: 600)
            insertSleepSession(context, device: device, startDate: base, deepDuration: 1_200)
            try context.save()
        }

        let totals = await service.sleepSessionTotals(deviceId: "device-1", since: base)

        #expect(totals == [SleepSessionTotal(startDate: base, deepMinutes: 20)])
    }

    @Test
    func hrvPointsAreAscendingAndSkipNilValues() async throws {
        let service = makeService()
        let base = Date(timeIntervalSince1970: 1_000_000)
        try await service.withModelContext { context in
            let device = insertDevice(context, deviceId: "device-1")
            insertHrvSample(context, device: device, timestamp: base.addingTimeInterval(120), value: 55)
            insertHrvSample(context, device: device, timestamp: base.addingTimeInterval(60), value: 48)
            insertHrvSample(context, device: device, timestamp: base.addingTimeInterval(180), value: nil)
            try context.save()
        }

        let points = await service.hrvPoints(deviceId: "device-1", since: base)

        #expect(points == [
            HrvPoint(timestamp: base.addingTimeInterval(60), value: 48),
            HrvPoint(timestamp: base.addingTimeInterval(120), value: 55),
        ])
    }

    @Test
    func hrvPointsRespectSinceWindow() async throws {
        let service = makeService()
        let base = Date(timeIntervalSince1970: 1_000_000)
        try await service.withModelContext { context in
            let device = insertDevice(context, deviceId: "device-1")
            insertHrvSample(context, device: device, timestamp: base.addingTimeInterval(-60), value: 40)
            insertHrvSample(context, device: device, timestamp: base, value: 50)
            try context.save()
        }

        let points = await service.hrvPoints(deviceId: "device-1", since: base)

        #expect(points == [HrvPoint(timestamp: base, value: 50)])
    }

    @Test
    func latestHeartRateSkipsSamplesWithoutValue() async throws {
        let service = makeService()
        let older = Date(timeIntervalSince1970: 1_000_000)
        let newer = older.addingTimeInterval(60)
        try await service.withModelContext { context in
            let device = insertDevice(context, deviceId: "device-1")
            insertSample(context, device: device, timestamp: older, heartRate: 100)
            insertSample(context, device: device, timestamp: newer)
            try context.save()
        }

        let point = await service.latestHeartRate(deviceId: "device-1")

        #expect(point == HeartRatePoint(timestamp: older, heartRate: 100))
    }

    @Test
    func latestHeartRateReturnsNewestSample() async throws {
        let service = makeService()
        let older = Date(timeIntervalSince1970: 1_000_000)
        let newer = older.addingTimeInterval(60)
        try await service.withModelContext { context in
            let device = insertDevice(context, deviceId: "device-1")
            insertSample(context, device: device, timestamp: older, heartRate: 100)
            insertSample(context, device: device, timestamp: newer, heartRate: 140)
            try context.save()
        }

        let point = await service.latestHeartRate(deviceId: "device-1")

        #expect(point == HeartRatePoint(timestamp: newer, heartRate: 140))
    }

    @Test
    func heartRateHistoryIsAscendingAndSkipsNilValues() async throws {
        let service = makeService()
        let base = Date(timeIntervalSince1970: 1_000_000)
        try await service.withModelContext { context in
            let device = insertDevice(context, deviceId: "device-1")
            insertSample(context, device: device, timestamp: base.addingTimeInterval(120), heartRate: 130)
            insertSample(context, device: device, timestamp: base.addingTimeInterval(60), heartRate: 120)
            insertSample(context, device: device, timestamp: base.addingTimeInterval(180))
            try context.save()
        }

        let history = await service.heartRateHistory(deviceId: "device-1", since: base)

        #expect(history == [
            HeartRatePoint(timestamp: base.addingTimeInterval(60), heartRate: 120),
            HeartRatePoint(timestamp: base.addingTimeInterval(120), heartRate: 130),
        ])
    }

    @Test
    func heartRateHistoryRespectsSinceWindow() async throws {
        let service = makeService()
        let base = Date(timeIntervalSince1970: 1_000_000)
        try await service.withModelContext { context in
            let device = insertDevice(context, deviceId: "device-1")
            insertSample(context, device: device, timestamp: base.addingTimeInterval(-60), heartRate: 110)
            insertSample(context, device: device, timestamp: base, heartRate: 120)
            try context.save()
        }

        let history = await service.heartRateHistory(deviceId: "device-1", since: base)

        #expect(history == [HeartRatePoint(timestamp: base, heartRate: 120)])
    }

    @Test
    func dailyTotalsTakeDayMaximumCumulativeValue() async throws {
        let service = makeService()
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_000_000))
        let nextDay = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        try await service.withModelContext { context in
            let device = insertDevice(context, deviceId: "device-1")
            insertSample(
                context, device: device, timestamp: day.addingTimeInterval(3_600),
                steps: 100, calories: 10, activeCalories: 5, moderateMinutes: 10,
                vigorousMinutes: 2, distance: 500, ascent: 20
            )
            insertSample(
                context, device: device, timestamp: day.addingTimeInterval(7_200),
                steps: 250, calories: 30, activeCalories: 12, moderateMinutes: 25,
                vigorousMinutes: 5, distance: 900, ascent: 45
            )
            insertSample(
                context, device: device, timestamp: nextDay.addingTimeInterval(3_600),
                steps: 50, calories: 5, activeCalories: 3, moderateMinutes: 4,
                vigorousMinutes: 1, distance: 200, ascent: 10
            )
            try context.save()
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
    func queriesAreIsolatedPerDevice() async throws {
        let service = makeService()
        let timestamp = Date(timeIntervalSince1970: 1_000_000)
        try await service.withModelContext { context in
            let deviceOne = insertDevice(context, deviceId: "device-1")
            let deviceTwo = insertDevice(context, deviceId: "device-2")
            insertSample(
                context, device: deviceOne, timestamp: timestamp,
                heartRate: 100, steps: 10, activeCalories: 4, distance: 100
            )
            insertSample(context, device: deviceTwo, timestamp: timestamp, heartRate: 200, steps: 20)
            insertSleepSession(context, device: deviceOne, startDate: timestamp, deepDuration: 600)
            insertSleepSession(context, device: deviceTwo, startDate: timestamp, deepDuration: 1_200)
            insertHrvSample(context, device: deviceOne, timestamp: timestamp, value: 45)
            insertHrvSample(context, device: deviceTwo, timestamp: timestamp, value: 60)
            try context.save()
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
    func unknownDeviceReturnsEmptyResults() async {
        let service = makeService()

        let point = await service.latestHeartRate(deviceId: "unknown")
        let history = await service.heartRateHistory(deviceId: "unknown", since: Date())
        let totals = await service.dailyActivityTotals(deviceId: "unknown", since: Date())
        let sleep = await service.sleepSessionTotals(deviceId: "unknown", since: Date())
        let hrv = await service.hrvPoints(deviceId: "unknown", since: Date())

        #expect(point == nil)
        #expect(history.isEmpty)
        #expect(totals.isEmpty)
        #expect(sleep.isEmpty)
        #expect(hrv.isEmpty)
    }
}
#endif
