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
        try service.modelContext.save()

        let point = await service.latestHeartRate(deviceId: "device-1")
        let history = await service.heartRateHistory(deviceId: "device-1", since: timestamp)
        let totals = await service.dailyActivityTotals(deviceId: "device-1", since: timestamp)

        #expect(point == HeartRatePoint(timestamp: timestamp, heartRate: 100))
        #expect(history == [HeartRatePoint(timestamp: timestamp, heartRate: 100)])
        #expect(totals == [DailyActivityTotal(
            date: Calendar.current.startOfDay(for: timestamp),
            steps: 10,
            calories: nil,
            activeCalories: 4,
            distance: 100
        )])
    }

    @Test
    func unknownDeviceReturnsEmptyResults() async {
        let service = makeService()

        let point = await service.latestHeartRate(deviceId: "unknown")
        let history = await service.heartRateHistory(deviceId: "unknown", since: Date())
        let totals = await service.dailyActivityTotals(deviceId: "unknown", since: Date())

        #expect(point == nil)
        #expect(history.isEmpty)
        #expect(totals.isEmpty)
    }
}
#endif
