/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios (GNU Affero General Public License
 version 3). */

#if canImport(SwiftData)
import Foundation
import SwiftData
import Testing
@testable import Persistence

@Suite("Persistence models")
struct PersistenceModelTests {
    @Test
    func deviceRoundTrip() throws {
        guard #available(macOS 14, iOS 17, *) else { return }
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: Device.self, configurations: configuration)
        let context = ModelContext(container)
        let lastSyncDate = Date(timeIntervalSince1970: 1_700_000_000)
        context.insert(
            Device(
                deviceId: "watch-1",
                name: "My watch",
                productName: "vívoactive 5",
                firmwareVersion: "1.20",
                lastSyncDate: lastSyncDate,
                batteryLevel: 85
            )
        )
        try context.save()

        let devices = try context.fetch(FetchDescriptor<Device>())
        #expect(devices.count == 1)
        let device = try #require(devices.first)
        #expect(device.deviceId == "watch-1")
        #expect(device.name == "My watch")
        #expect(device.productName == "vívoactive 5")
        #expect(device.firmwareVersion == "1.20")
        #expect(device.lastSyncDate == lastSyncDate)
        #expect(device.batteryLevel == 85)
    }

    @Test
    func deviceIdIsUniqueInSchema() throws {
        guard #available(macOS 14, iOS 17, *) else { return }
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: Device.self, configurations: configuration)
        let entity = try #require(container.schema.entities.first { $0.name == "Device" })
        let attribute = try #require(entity.attributesByName["deviceId"])
        #expect(attribute.isUnique)
    }

    @Test
    func activitySampleStoresMetricsAndDeviceLink() throws {
        guard #available(macOS 14, iOS 17, *) else { return }
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: Device.self, ActivitySample.self, configurations: configuration)
        let context = ModelContext(container)
        let device = Device(deviceId: "watch-1", name: "My watch")
        context.insert(device)
        let timestamp = Date(timeIntervalSince1970: 1_758_499_200)
        context.insert(
            ActivitySample(
                timestamp: timestamp,
                heartRate: 72,
                calories: 135.5,
                steps: 1200,
                distance: 850.25,
                activeTime: 3600,
                device: device
            )
        )
        try context.save()

        let samples = try context.fetch(FetchDescriptor<ActivitySample>())
        #expect(samples.count == 1)
        let sample = try #require(samples.first)
        #expect(sample.timestamp == timestamp)
        #expect(sample.heartRate == 72)
        #expect(sample.calories == 135.5)
        #expect(sample.steps == 1200)
        #expect(sample.distance == 850.25)
        #expect(sample.activeTime == 3600)
        #expect(sample.device?.deviceId == "watch-1")
    }

    @Test
    func workoutRoundTrip() throws {
        guard #available(macOS 14, iOS 17, *) else { return }
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: Device.self, Workout.self, configurations: configuration)
        let context = ModelContext(container)
        let device = Device(deviceId: "watch-1", name: "My watch")
        context.insert(device)
        let startDate = Date(timeIntervalSince1970: 1_758_499_200)
        let endDate = startDate.addingTimeInterval(1800)
        context.insert(
            Workout(title: "Morning run", startDate: startDate, sport: "running", endDate: endDate, device: device)
        )
        try context.save()

        let workouts = try context.fetch(FetchDescriptor<Workout>())
        #expect(workouts.count == 1)
        let workout = try #require(workouts.first)
        #expect(workout.title == "Morning run")
        #expect(workout.sport == "running")
        #expect(workout.startDate == startDate)
        #expect(workout.endDate == endDate)
        #expect(workout.device?.deviceId == "watch-1")
    }

    @Test
    func sleepSessionRoundTrip() throws {
        guard #available(macOS 14, iOS 17, *) else { return }
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: SleepSession.self, configurations: configuration)
        let context = ModelContext(container)
        let startDate = Date(timeIntervalSince1970: 1_758_499_200)
        let endDate = startDate.addingTimeInterval(28_800)
        context.insert(
            SleepSession(
                startDate: startDate,
                endDate: endDate,
                deepDuration: 5400,
                lightDuration: 14_400,
                remDuration: 7200,
                awakeDuration: 1800
            )
        )
        try context.save()

        let sessions = try context.fetch(FetchDescriptor<SleepSession>())
        #expect(sessions.count == 1)
        let session = try #require(sessions.first)
        #expect(session.startDate == startDate)
        #expect(session.endDate == endDate)
        #expect(session.deepDuration == 5400)
        #expect(session.lightDuration == 14_400)
        #expect(session.remDuration == 7200)
        #expect(session.awakeDuration == 1800)
        #expect(session.device == nil)
    }

    @Test
    func paiScoreRoundTrip() throws {
        guard #available(macOS 14, iOS 17, *) else { return }
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: PaiScore.self, configurations: configuration)
        let context = ModelContext(container)
        let date = Date(timeIntervalSince1970: 1_758_499_200)
        context.insert(PaiScore(date: date, value: 42.5))
        try context.save()

        let scores = try context.fetch(FetchDescriptor<PaiScore>())
        #expect(scores.count == 1)
        let score = try #require(scores.first)
        #expect(score.date == date)
        #expect(score.value == 42.5)
    }

    @Test
    func paiScoreDateIsUniqueInSchema() throws {
        guard #available(macOS 14, iOS 17, *) else { return }
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: PaiScore.self, configurations: configuration)
        let entity = try #require(container.schema.entities.first { $0.name == "PaiScore" })
        let attribute = try #require(entity.attributesByName["date"])
        #expect(attribute.isUnique)
    }
}
#endif
