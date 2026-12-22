#if canImport(SwiftData)
import Foundation
import Persistence
import SwiftData
import Testing
@testable import GarminCore
@testable import GarminSyncIos

@MainActor
struct HealthStatsRepositoryTests {
    private func makeService() -> SyncPersistenceService {
        SyncPersistenceService(configuration: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    private func insertDevice(_ service: SyncPersistenceService, deviceId: String) -> Device {
        let device = Device(deviceId: deviceId, name: "Watch \(deviceId)")
        service.modelContext.insert(device)
        return device
    }

    private func insertSample(
        _ service: SyncPersistenceService,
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
        service.modelContext.insert(ActivitySample(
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
        _ service: SyncPersistenceService,
        device: Device,
        startDate: Date,
        deepDuration: TimeInterval = 0,
        lightDuration: TimeInterval = 0,
        remDuration: TimeInterval = 0,
        awakeDuration: TimeInterval = 0,
        overallScore: Int? = nil
    ) {
        service.modelContext.insert(SleepSession(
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
        _ service: SyncPersistenceService,
        device: Device,
        timestamp: Date,
        value: Double?
    ) {
        service.modelContext.insert(HrvSample(timestamp: timestamp, value: value, device: device))
    }

    @Test
    func sleepSessionTotalsConvertDurationsToMinutesAndSortAscending() async throws {
        let service = makeService()
        let device = insertDevice(service, deviceId: "device-1")
        let base = Date(timeIntervalSince1970: 1_000_000)
        insertSleepSession(
            service, device: device, startDate: base.addingTimeInterval(7_200),
            deepDuration: 3_600, lightDuration: 1_800, remDuration: 600, awakeDuration: 300,
            overallScore: 80
        )
        insertSleepSession(
            service, device: device, startDate: base.addingTimeInterval(3_600),
            deepDuration: 7_200, lightDuration: 3_600, remDuration: 1_200
        )
        try service.modelContext.save()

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
        let device = insertDevice(service, deviceId: "device-1")
        let base = Date(timeIntervalSince1970: 1_000_000)
        insertSleepSession(service, device: device, startDate: base.addingTimeInterval(-60), deepDuration: 600)
        insertSleepSession(service, device: device, startDate: base, deepDuration: 1_200)
        try service.modelContext.save()

        let totals = await service.sleepSessionTotals(deviceId: "device-1", since: base)

        #expect(totals == [SleepSessionTotal(startDate: base, deepMinutes: 20)])
    }

    @Test
    func hrvPointsAreAscendingAndSkipNilValues() async throws {
        let service = makeService()
        let device = insertDevice(service, deviceId: "device-1")
        let base = Date(timeIntervalSince1970: 1_000_000)
        insertHrvSample(service, device: device, timestamp: base.addingTimeInterval(120), value: 55)
        insertHrvSample(service, device: device, timestamp: base.addingTimeInterval(60), value: 48)
        insertHrvSample(service, device: device, timestamp: base.addingTimeInterval(180), value: nil)
        try service.modelContext.save()

        let points = await service.hrvPoints(deviceId: "device-1", since: base)

        #expect(points == [
            HrvPoint(timestamp: base.addingTimeInterval(60), value: 48),
            HrvPoint(timestamp: base.addingTimeInterval(120), value: 55),
        ])
    }

    @Test
    func hrvPointsRespectSinceWindow() async throws {
        let service = makeService()
        let device = insertDevice(service, deviceId: "device-1")
        let base = Date(timeIntervalSince1970: 1_000_000)
        insertHrvSample(service, device: device, timestamp: base.addingTimeInterval(-60), value: 40)
        insertHrvSample(service, device: device, timestamp: base, value: 50)
        try service.modelContext.save()

        let points = await service.hrvPoints(deviceId: "device-1", since: base)

        #expect(points == [HrvPoint(timestamp: base, value: 50)])
    }

    @Test
    func latestHeartRateSkipsSamplesWithoutValue() async throws {
        let service = makeService()
        let device = insertDevice(service, deviceId: "device-1")
        let older = Date(timeIntervalSince1970: 1_000_000)
        let newer = older.addingTimeInterval(60)
        insertSample(service, device: device, timestamp: older, heartRate: 100)
        insertSample(service, device: device, timestamp: newer)
        try service.modelContext.save()

        let point = await service.latestHeartRate(deviceId: "device-1")

        #expect(point == HeartRatePoint(timestamp: older, heartRate: 100))
    }

    @Test
    func latestHeartRateReturnsNewestSample() async throws {
        let service = makeService()
        let device = insertDevice(service, deviceId: "device-1")
        let older = Date(timeIntervalSince1970: 1_000_000)
        let newer = older.addingTimeInterval(60)
        insertSample(service, device: device, timestamp: older, heartRate: 100)
        insertSample(service, device: device, timestamp: newer, heartRate: 140)
        try service.modelContext.save()

        let point = await service.latestHeartRate(deviceId: "device-1")

        #expect(point == HeartRatePoint(timestamp: newer, heartRate: 140))
    }

    @Test
    func heartRateHistoryIsAscendingAndSkipsNilValues() async throws {
        let service = makeService()
        let device = insertDevice(service, deviceId: "device-1")
        let base = Date(timeIntervalSince1970: 1_000_000)
        insertSample(service, device: device, timestamp: base.addingTimeInterval(120), heartRate: 130)
        insertSample(service, device: device, timestamp: base.addingTimeInterval(60), heartRate: 120)
        insertSample(service, device: device, timestamp: base.addingTimeInterval(180))
        try service.modelContext.save()

        let history = await service.heartRateHistory(deviceId: "device-1", since: base)

        #expect(history == [
            HeartRatePoint(timestamp: base.addingTimeInterval(60), heartRate: 120),
            HeartRatePoint(timestamp: base.addingTimeInterval(120), heartRate: 130),
        ])
    }

    @Test
    func heartRateHistoryRespectsSinceWindow() async throws {
        let service = makeService()
        let device = insertDevice(service, deviceId: "device-1")
        let base = Date(timeIntervalSince1970: 1_000_000)
        insertSample(service, device: device, timestamp: base.addingTimeInterval(-60), heartRate: 110)
        insertSample(service, device: device, timestamp: base, heartRate: 120)
        try service.modelContext.save()

        let history = await service.heartRateHistory(deviceId: "device-1", since: base)

        #expect(history == [HeartRatePoint(timestamp: base, heartRate: 120)])
    }

    @Test
    func dailyTotalsTakeDayMaximumCumulativeValue() async throws {
        let service = makeService()
        let device = insertDevice(service, deviceId: "device-1")
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_000_000))
        insertSample(
            service, device: device, timestamp: day.addingTimeInterval(3_600),
            steps: 100, calories: 10, activeCalories: 5, moderateMinutes: 10,
            vigorousMinutes: 2, distance: 500, ascent: 20
        )
        insertSample(
            service, device: device, timestamp: day.addingTimeInterval(7_200),
            steps: 250, calories: 30, activeCalories: 12, moderateMinutes: 25,
            vigorousMinutes: 5, distance: 900, ascent: 45
        )
        let nextDay = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        insertSample(
            service, device: device, timestamp: nextDay.addingTimeInterval(3_600),
            steps: 50, calories: 5, activeCalories: 3, moderateMinutes: 4,
            vigorousMinutes: 1, distance: 200, ascent: 10
        )
        try service.modelContext.save()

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
        let deviceOne = insertDevice(service, deviceId: "device-1")
        let deviceTwo = insertDevice(service, deviceId: "device-2")
        let timestamp = Date(timeIntervalSince1970: 1_000_000)
        insertSample(
            service, device: deviceOne, timestamp: timestamp,
            heartRate: 100, steps: 10, activeCalories: 4, distance: 100
        )
        insertSample(service, device: deviceTwo, timestamp: timestamp, heartRate: 200, steps: 20)
        insertSleepSession(service, device: deviceOne, startDate: timestamp, deepDuration: 600)
        insertSleepSession(service, device: deviceTwo, startDate: timestamp, deepDuration: 1_200)
        insertHrvSample(service, device: deviceOne, timestamp: timestamp, value: 45)
        insertHrvSample(service, device: deviceTwo, timestamp: timestamp, value: 60)
        try service.modelContext.save()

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
