import Domain
import Foundation
import Persistence
import SQLiteData
import Testing
@testable import Data

/// R3.3: the widget recomputes readiness through the shared Domain pipeline
/// and matches the app for identical store contents — both repository
/// implementations run `HealthInsights` over the same seeded in-memory
/// database and must produce identical readiness. R3.1: the app and the
/// widget resolve the same shared database URL in the App Group container.
struct ReadinessEquivalenceTests {
    private let calendar = Calendar.current
    private let deviceId = "device-1"

    /// Fixed "now": noon on an arbitrary day, so all day windows are
    /// deterministic (mirrors `HealthInsightsTests`).
    private var now: Date {
        let day = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))
        return calendar.date(byAdding: .hour, value: 12, to: day) ?? day
    }

    private func day(_ offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)) ?? now
    }

    private func date(offset: Int, hour: Int, minute: Int = 0) -> Date {
        var components = calendar.dateComponents([.year, .month, .day], from: day(offset))
        components.hour = hour
        components.minute = minute
        return calendar.date(from: components) ?? day(offset)
    }

    /// Nocturnal HRV samples for the night of day `offset` (23:00 that
    /// evening through 05:00 the next morning), all with the given value.
    private func hrvNight(_ offset: Int, value: Double) -> [(Date, Double)] {
        [
            (date(offset: offset, hour: 23), value),
            (date(offset: offset + 1, hour: 1), value),
            (date(offset: offset + 1, hour: 3), value),
            (date(offset: offset + 1, hour: 5), value),
        ]
    }

    /// Overnight heart-rate samples for the night of day `offset`: hourly
    /// from 23:00 through 05:00 at a constant heart rate.
    private func hrNight(_ offset: Int, heartRate: Int) -> [(Date, Int)] {
        let start = date(offset: offset, hour: 23)
        return (0...6).map { step in
            (start.addingTimeInterval(Double(step * 3600)), heartRate)
        }
    }

    /// Seeds the shared-store fixture: 30 baseline nights (offsets -36..-7)
    /// with deep 100 / light 300 / rem 100 minutes, nocturnal HRV 100 and
    /// overnight HR 50; recent nights (offsets -6..-2) unchanged; the last
    /// night (offset -1) stronger; 28 activity days (offsets -27..0) with
    /// moderate workload 50. Durations are persisted in seconds.
    private func seed(_ db: Database) throws {
        let device = Device(deviceId: deviceId, name: "Test Watch")
        try Device.insert { device }.execute(db)

        for offset in stride(from: -36, through: -7, by: 1) {
            try insertNight(db, device: device, offset: offset, spec: NightSpec())
        }
        for offset in stride(from: -6, through: -2, by: 1) {
            try insertNight(db, device: device, offset: offset, spec: NightSpec())
        }
        var lastNight = NightSpec()
        lastNight.deep = 115
        lastNight.light = 345
        lastNight.rem = 115
        lastNight.hrv = 120
        lastNight.rhr = 45
        try insertNight(db, device: device, offset: -1, spec: lastNight)

        for offset in stride(from: -27, through: 0, by: 1) {
            try ActivitySample.insert {
                ActivitySample(
                    timestamp: date(offset: offset, hour: 12),
                    moderateActivityMinutes: 50,
                    vigorousActivityMinutes: 0,
                    deviceID: device.id
                )
            }
            .execute(db)
        }
    }

    private func insertNight(_ db: Database, device: Device, offset: Int, spec: NightSpec) throws {
        let start = date(offset: offset, hour: 23)
        try SleepSession.insert {
            SleepSession(
                startDate: start,
                // The session spans time-to-bed to wake-up; the insight
                // night attribution reads both from the data.
                endDate: start.addingTimeInterval(8 * 3_600),
                deepDuration: spec.deep * 60,
                lightDuration: spec.light * 60,
                remDuration: spec.rem * 60,
                deviceID: device.id
            )
        }
        .execute(db)
        for (timestamp, value) in hrvNight(offset, value: spec.hrv) {
            try HrvSample.insert { HrvSample(timestamp: timestamp, value: value, deviceID: device.id) }
                .execute(db)
        }
        for (timestamp, heartRate) in hrNight(offset, heartRate: spec.rhr) {
            try ActivitySample.insert {
                ActivitySample(timestamp: timestamp, heartRate: heartRate, deviceID: device.id)
            }
            .execute(db)
        }
    }

    /// Seeds a fresh in-memory store with the fixture. Sync context so the
    /// queue's synchronous `write` is used.
    private func makeSeededQueue() throws -> DatabaseQueue {
        let queue = try PersistenceDatabase.makeQueue()
        try queue.write { db in try seed(db) }
        return queue
    }

    @Test
    func widgetReadinessMatchesAppReadinessForIdenticalStoreContents() async throws {
        let queue = try makeSeededQueue()

        let widgetRepository = SharedStoreHealthStatsRepository(queue: queue)
        let appRepository = SyncPersistenceService(database: queue)

        let widgetSnapshot = await HealthInsights(repository: widgetRepository).execute(
            deviceId: deviceId, now: now
        )
        let appSnapshot = await HealthInsights(repository: appRepository).execute(
            deviceId: deviceId, now: now
        )

        let widgetReadiness = try #require(widgetSnapshot.readiness)
        let appReadiness = try #require(appSnapshot.readiness)
        #expect(widgetReadiness == appReadiness)
    }

    @Test
    func appAndWidgetResolveSameSharedDatabaseURL() throws {
        let widgetURL = try #require(SharedStore.databaseURL())

        #expect(SyncPersistenceService.defaultDatabasePath == widgetURL.path)
    }

    private struct NightSpec {
        var deep = 100.0
        var light = 300.0
        var rem = 100.0
        var hrv = 100.0
        var rhr = 50
    }
}
