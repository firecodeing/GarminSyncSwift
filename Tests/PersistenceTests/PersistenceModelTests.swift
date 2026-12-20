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

    @Test
    func activityRecordLinksToWorkoutAndDevice() throws {
        guard #available(macOS 14, iOS 17, *) else { return }
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(
            for: Device.self, Workout.self, ActivityRecord.self,
            configurations: configuration
        )
        let context = ModelContext(container)
        let device = Device(deviceId: "watch-1", name: "My watch")
        context.insert(device)
        let workout = Workout(
            title: "Morning run",
            startDate: Date(timeIntervalSince1970: 1_758_499_200),
            device: device
        )
        context.insert(workout)
        let timestamp = Date(timeIntervalSince1970: 1_758_499_260)
        context.insert(ActivityRecord(
            timestamp: timestamp,
            heartRate: 150,
            cadence: 80,
            distance: 100,
            speed: 2.5,
            power: 200,
            altitude: 120,
            temperature: 20,
            latitude: 10.35,
            longitude: -10.35,
            workout: workout,
            device: device
        ))
        try context.save()

        let records = try context.fetch(FetchDescriptor<ActivityRecord>())
        #expect(records.count == 1)
        let record = try #require(records.first)
        #expect(record.timestamp == timestamp)
        #expect(record.heartRate == 150)
        #expect(record.latitude == 10.35)
        #expect(record.workout?.title == "Morning run")
        #expect(record.device?.deviceId == "watch-1")
    }

    @Test
    func weightAndBloodPressureEntriesRoundTrip() throws {
        guard #available(macOS 14, iOS 17, *) else { return }
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(
            for: WeightEntry.self, BloodPressureEntry.self,
            configurations: configuration
        )
        let context = ModelContext(container)
        let date = Date(timeIntervalSince1970: 1_758_499_200)
        context.insert(WeightEntry(
            date: date,
            weight: 75.5,
            percentFat: 18.0,
            bmi: 22.5,
            muscleMass: 32.0,
            boneMass: 3.5
        ))
        context.insert(BloodPressureEntry(
            date: date,
            systolic: 120,
            diastolic: 80,
            meanArterialPressure: 93,
            heartRate: 60
        ))
        try context.save()

        let weights = try context.fetch(FetchDescriptor<WeightEntry>())
        #expect(weights.count == 1)
        let weight = try #require(weights.first)
        #expect(weight.weight == 75.5)
        #expect(weight.bmi == 22.5)

        let pressures = try context.fetch(FetchDescriptor<BloodPressureEntry>())
        #expect(pressures.count == 1)
        let pressure = try #require(pressures.first)
        #expect(pressure.systolic == 120)
        #expect(pressure.meanArterialPressure == 93)
    }

    @Test
    func migrationPreservesExistingRows() throws {
        guard #available(macOS 14, iOS 17, *) else { return }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("persistence-migration-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: url) }

        // Simulate a store created by an app version before the FIT parsing
        // feature: schema version 1 with only the original models.
        do {
            let configuration = ModelConfiguration(url: url)
            let container = try ModelContainer(
                for: PersistenceSchemaV1Models.Device.self,
                PersistenceSchemaV1Models.ActivitySample.self,
                PersistenceSchemaV1Models.Workout.self,
                PersistenceSchemaV1Models.SleepSession.self,
                PersistenceSchemaV1Models.PaiScore.self,
                configurations: configuration
            )
            let context = ModelContext(container)
            let device = PersistenceSchemaV1Models.Device(deviceId: "watch-1", name: "My watch")
            context.insert(device)
            let startDate = Date(timeIntervalSince1970: 1_758_499_200)
            context.insert(PersistenceSchemaV1Models.Workout(
                title: "Morning run",
                startDate: startDate,
                device: device
            ))
            context.insert(PersistenceSchemaV1Models.SleepSession(
                startDate: startDate,
                deepDuration: 5400,
                device: device
            ))
            context.insert(PersistenceSchemaV1Models.PaiScore(date: startDate, value: 42.5, device: device))
            try context.save()
        }

        // Opening the same store with the versioned schema migrates it
        // without losing any existing rows.
        let configuration = ModelConfiguration(url: url)
        let container = try ModelContainer(
            for: Device.self, ActivitySample.self, Workout.self, SleepSession.self, PaiScore.self,
            ActivityRecord.self, WorkoutLap.self, StressSample.self, BodyBatterySample.self,
            Spo2Sample.self, RespirationRateSample.self, HrvSample.self, RestingHeartRateEntry.self,
            RestingMetabolicRateEntry.self, SleepAssessmentEntry.self, NapEntry.self,
            SleepDisruptionEntry.self, HrvSummaryEntry.self, WeightEntry.self, BloodPressureEntry.self,
            migrationPlan: PersistenceMigrationPlan.self,
            configurations: configuration
        )
        let context = ModelContext(container)

        let devices = try context.fetch(FetchDescriptor<Device>())
        #expect(devices.count == 1)
        #expect(try #require(devices.first).deviceId == "watch-1")

        let workouts = try context.fetch(FetchDescriptor<Workout>())
        #expect(workouts.count == 1)
        let workout = try #require(workouts.first)
        #expect(workout.title == "Morning run")
        #expect(workout.device?.deviceId == "watch-1")
        // New optional attributes are nil after the migration.
        #expect(workout.distance == nil)

        let sessions = try context.fetch(FetchDescriptor<SleepSession>())
        #expect(sessions.count == 1)
        #expect(try #require(sessions.first).deepDuration == 5400)

        let scores = try context.fetch(FetchDescriptor<PaiScore>())
        #expect(scores.count == 1)
        #expect(try #require(scores.first).value == 42.5)

        // New models are usable on the migrated store.
        context.insert(ActivityRecord(timestamp: Date(), workout: workout))
        try context.save()
        #expect(try context.fetch(FetchDescriptor<ActivityRecord>()).count == 1)
    }
}
#endif
