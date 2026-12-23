/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios (GNU Affero General Public License
 version 3). */

import Foundation
import SQLiteData
import Testing
@testable import Persistence

@Suite("Persistence models")
struct PersistenceModelTests {
    /// Each test gets a fresh in-memory store with the full schema.
    private func makeDatabase() throws -> DatabaseQueue {
        try PersistenceDatabase.makeQueue()
    }

    @Test
    func deviceRoundTrip() throws {
        let db = try makeDatabase()
        let lastSyncDate = Date(timeIntervalSince1970: 1_700_000_000)
        let device = Device(
            deviceId: "watch-1",
            name: "My watch",
            productName: "Test Device",
            firmwareVersion: "1.20",
            lastSyncDate: lastSyncDate,
            batteryLevel: 85
        )
        try db.write { db in try Device.insert { device }.execute(db) }

        let devices = try db.read { db in try Device.all.fetchAll(db) }
        #expect(devices.count == 1)
        let fetched = try #require(devices.first)
        #expect(fetched.deviceId == "watch-1")
        #expect(fetched.name == "My watch")
        #expect(fetched.productName == "Test Device")
        #expect(fetched.firmwareVersion == "1.20")
        #expect(fetched.lastSyncDate == lastSyncDate)
        #expect(fetched.batteryLevel == 85)
    }

    @Test
    func paiScoreRoundTrip() throws {
        let db = try makeDatabase()
        let device = Device(deviceId: "watch-1", name: "My watch")
        let date = Date(timeIntervalSince1970: 1_758_499_200)
        try db.write { db in
            try Device.insert { device }.execute(db)
            try PaiScore.insert { PaiScore(date: date, value: 42.5, deviceID: device.id) }.execute(db)
        }

        let scores = try db.read { db in try PaiScore.all.fetchAll(db) }
        #expect(scores.count == 1)
        let score = try #require(scores.first)
        #expect(score.date == date)
        #expect(score.value == 42.5)
        #expect(score.deviceID == device.id)
    }

    @Test
    func activitySampleStoresMetricsAndDeviceLink() throws {
        let db = try makeDatabase()
        let device = Device(deviceId: "watch-1", name: "My watch")
        let timestamp = Date(timeIntervalSince1970: 1_758_499_200)
        try db.write { db in
            try Device.insert { device }.execute(db)
            try ActivitySample.insert {
                ActivitySample(
                    timestamp: timestamp,
                    heartRate: 72,
                    calories: 135.5,
                    activeCalories: 250,
                    steps: 1200,
                    distance: 850.25,
                    activeTime: 3600,
                    deviceID: device.id
                )
            }
            .execute(db)
        }

        let samples = try db.read { db in try ActivitySample.all.fetchAll(db) }
        #expect(samples.count == 1)
        let sample = try #require(samples.first)
        #expect(sample.timestamp == timestamp)
        #expect(sample.heartRate == 72)
        #expect(sample.calories == 135.5)
        #expect(sample.activeCalories == 250)
        #expect(sample.steps == 1200)
        #expect(sample.distance == 850.25)
        #expect(sample.activeTime == 3600)
        #expect(sample.deviceID == device.id)
    }

    @Test
    func workoutRoundTrip() throws {
        let db = try makeDatabase()
        let device = Device(deviceId: "watch-1", name: "My watch")
        let startDate = Date(timeIntervalSince1970: 1_758_499_200)
        let endDate = startDate.addingTimeInterval(1800)
        try db.write { db in
            try Device.insert { device }.execute(db)
            try Workout.insert {
                Workout(
                    title: "Morning run",
                    startDate: startDate,
                    sport: "running",
                    endDate: endDate,
                    deviceID: device.id
                )
            }
            .execute(db)
        }

        let workouts = try db.read { db in try Workout.all.fetchAll(db) }
        #expect(workouts.count == 1)
        let workout = try #require(workouts.first)
        #expect(workout.title == "Morning run")
        #expect(workout.sport == "running")
        #expect(workout.startDate == startDate)
        #expect(workout.endDate == endDate)
        #expect(workout.deviceID == device.id)
    }

    @Test
    func workoutLapLinksToWorkoutAndDevice() throws {
        let db = try makeDatabase()
        let device = Device(deviceId: "watch-1", name: "My watch")
        let startDate = Date(timeIntervalSince1970: 1_758_499_200)
        try db.write { db in
            try Device.insert { device }.execute(db)
            let workout = Workout(title: "Morning run", startDate: startDate, deviceID: device.id)
            try Workout.insert { workout }.execute(db)
            try WorkoutLap.insert {
                WorkoutLap(
                    startTime: startDate,
                    duration: 600,
                    distance: 5000,
                    workoutID: workout.id,
                    deviceID: device.id
                )
            }
            .execute(db)
        }

        let laps = try db.read { db in try WorkoutLap.all.fetchAll(db) }
        #expect(laps.count == 1)
        let lap = try #require(laps.first)
        #expect(lap.startTime == startDate)
        #expect(lap.duration == 600)
        #expect(lap.workoutID != nil)
        #expect(lap.deviceID == device.id)
        let workouts = try db.read { db in try Workout.all.fetchAll(db) }
        #expect(lap.workoutID == workouts.first?.id)
    }

    @Test
    func activityRecordLinksToWorkoutAndDevice() throws {
        let db = try makeDatabase()
        let device = Device(deviceId: "watch-1", name: "My watch")
        let startDate = Date(timeIntervalSince1970: 1_758_499_200)
        let timestamp = Date(timeIntervalSince1970: 1_758_499_260)
        try db.write { db in
            try Device.insert { device }.execute(db)
            let workout = Workout(title: "Morning run", startDate: startDate, deviceID: device.id)
            try Workout.insert { workout }.execute(db)
            try ActivityRecord.insert {
                ActivityRecord(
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
                    workoutID: workout.id,
                    deviceID: device.id
                )
            }
            .execute(db)
        }

        let records = try db.read { db in try ActivityRecord.all.fetchAll(db) }
        #expect(records.count == 1)
        let record = try #require(records.first)
        #expect(record.timestamp == timestamp)
        #expect(record.heartRate == 150)
        #expect(record.latitude == 10.35)
        #expect(record.workoutID != nil)
        #expect(record.deviceID == device.id)
    }

    @Test
    func sleepSessionRoundTrip() throws {
        let db = try makeDatabase()
        let startDate = Date(timeIntervalSince1970: 1_758_499_200)
        let endDate = startDate.addingTimeInterval(28_800)
        try db.write { db in
            try SleepSession.insert {
                SleepSession(
                    startDate: startDate,
                    endDate: endDate,
                    deepDuration: 5400,
                    lightDuration: 14_400,
                    remDuration: 7200,
                    awakeDuration: 1800
                )
            }
            .execute(db)
        }

        let sessions = try db.read { db in try SleepSession.all.fetchAll(db) }
        #expect(sessions.count == 1)
        let session = try #require(sessions.first)
        #expect(session.startDate == startDate)
        #expect(session.endDate == endDate)
        #expect(session.deepDuration == 5400)
        #expect(session.lightDuration == 14_400)
        #expect(session.remDuration == 7200)
        #expect(session.awakeDuration == 1800)
        #expect(session.deviceID == nil)
    }

    @Test
    func sleepStageEventRoundTrip() throws {
        let db = try makeDatabase()
        let device = Device(deviceId: "watch-1", name: "My watch")
        let startDate = Date(timeIntervalSince1970: 1_758_499_200)
        let endDate = startDate.addingTimeInterval(3600)
        try db.write { db in
            try Device.insert { device }.execute(db)
            try SleepStageEvent.insert {
                SleepStageEvent(startDate: startDate, endDate: endDate, stage: "deep", deviceID: device.id)
            }
            .execute(db)
        }

        let events = try db.read { db in try SleepStageEvent.all.fetchAll(db) }
        #expect(events.count == 1)
        let event = try #require(events.first)
        #expect(event.startDate == startDate)
        #expect(event.endDate == endDate)
        #expect(event.stage == "deep")
        #expect(event.deviceID == device.id)
    }

    @Test
    func stressSampleRoundTrip() throws {
        let db = try makeDatabase()
        let device = Device(deviceId: "watch-1", name: "My watch")
        let timestamp = Date(timeIntervalSince1970: 1_758_499_200)
        try db.write { db in
            try Device.insert { device }.execute(db)
            try StressSample.insert { StressSample(timestamp: timestamp, value: 42, deviceID: device.id) }
                .execute(db)
        }

        let samples = try db.read { db in try StressSample.all.fetchAll(db) }
        #expect(samples.count == 1)
        let sample = try #require(samples.first)
        #expect(sample.timestamp == timestamp)
        #expect(sample.value == 42)
        #expect(sample.deviceID == device.id)
    }

    @Test
    func bodyBatterySampleRoundTrip() throws {
        let db = try makeDatabase()
        let device = Device(deviceId: "watch-1", name: "My watch")
        let timestamp = Date(timeIntervalSince1970: 1_758_499_200)
        try db.write { db in
            try Device.insert { device }.execute(db)
            try BodyBatterySample.insert {
                BodyBatterySample(timestamp: timestamp, level: 80, deviceID: device.id)
            }
            .execute(db)
        }

        let samples = try db.read { db in try BodyBatterySample.all.fetchAll(db) }
        #expect(samples.count == 1)
        let sample = try #require(samples.first)
        #expect(sample.timestamp == timestamp)
        #expect(sample.level == 80)
        #expect(sample.deviceID == device.id)
    }

    @Test
    func spo2SampleRoundTrip() throws {
        let db = try makeDatabase()
        let device = Device(deviceId: "watch-1", name: "My watch")
        let timestamp = Date(timeIntervalSince1970: 1_758_499_200)
        try db.write { db in
            try Device.insert { device }.execute(db)
            try Spo2Sample.insert {
                Spo2Sample(timestamp: timestamp, reading: 97, confidence: 90, mode: "resting", deviceID: device.id)
            }
            .execute(db)
        }

        let samples = try db.read { db in try Spo2Sample.all.fetchAll(db) }
        #expect(samples.count == 1)
        let sample = try #require(samples.first)
        #expect(sample.timestamp == timestamp)
        #expect(sample.reading == 97)
        #expect(sample.confidence == 90)
        #expect(sample.mode == "resting")
        #expect(sample.deviceID == device.id)
    }

    @Test
    func respirationRateSampleRoundTrip() throws {
        let db = try makeDatabase()
        let device = Device(deviceId: "watch-1", name: "My watch")
        let timestamp = Date(timeIntervalSince1970: 1_758_499_200)
        try db.write { db in
            try Device.insert { device }.execute(db)
            try RespirationRateSample.insert {
                RespirationRateSample(timestamp: timestamp, rate: 14.5, deviceID: device.id)
            }
            .execute(db)
        }

        let samples = try db.read { db in try RespirationRateSample.all.fetchAll(db) }
        #expect(samples.count == 1)
        let sample = try #require(samples.first)
        #expect(sample.timestamp == timestamp)
        #expect(sample.rate == 14.5)
        #expect(sample.deviceID == device.id)
    }

    @Test
    func hrvSampleRoundTrip() throws {
        let db = try makeDatabase()
        let device = Device(deviceId: "watch-1", name: "My watch")
        let timestamp = Date(timeIntervalSince1970: 1_758_499_200)
        try db.write { db in
            try Device.insert { device }.execute(db)
            try HrvSample.insert { HrvSample(timestamp: timestamp, value: 55.5, deviceID: device.id) }
                .execute(db)
        }

        let samples = try db.read { db in try HrvSample.all.fetchAll(db) }
        #expect(samples.count == 1)
        let sample = try #require(samples.first)
        #expect(sample.timestamp == timestamp)
        #expect(sample.value == 55.5)
        #expect(sample.deviceID == device.id)
    }

    @Test
    func restingHeartRateEntryRoundTrip() throws {
        let db = try makeDatabase()
        let device = Device(deviceId: "watch-1", name: "My watch")
        let date = Date(timeIntervalSince1970: 1_758_499_200)
        try db.write { db in
            try Device.insert { device }.execute(db)
            try RestingHeartRateEntry.insert {
                RestingHeartRateEntry(
                    date: date,
                    restingHeartRate: 60,
                    currentDayRestingHeartRate: 62,
                    deviceID: device.id
                )
            }
            .execute(db)
        }

        let entries = try db.read { db in try RestingHeartRateEntry.all.fetchAll(db) }
        #expect(entries.count == 1)
        let entry = try #require(entries.first)
        #expect(entry.date == date)
        #expect(entry.restingHeartRate == 60)
        #expect(entry.currentDayRestingHeartRate == 62)
        #expect(entry.deviceID == device.id)
    }

    @Test
    func restingMetabolicRateEntryRoundTrip() throws {
        let db = try makeDatabase()
        let device = Device(deviceId: "watch-1", name: "My watch")
        let date = Date(timeIntervalSince1970: 1_758_499_200)
        try db.write { db in
            try Device.insert { device }.execute(db)
            try RestingMetabolicRateEntry.insert {
                RestingMetabolicRateEntry(date: date, restingMetabolicRate: 1500, deviceID: device.id)
            }
            .execute(db)
        }

        let entries = try db.read { db in try RestingMetabolicRateEntry.all.fetchAll(db) }
        #expect(entries.count == 1)
        let entry = try #require(entries.first)
        #expect(entry.date == date)
        #expect(entry.restingMetabolicRate == 1500)
        #expect(entry.deviceID == device.id)
    }

    @Test
    func sleepAssessmentEntryRoundTrip() throws {
        let db = try makeDatabase()
        let device = Device(deviceId: "watch-1", name: "My watch")
        let date = Date(timeIntervalSince1970: 1_758_499_200)
        try db.write { db in
            try Device.insert { device }.execute(db)
            try SleepAssessmentEntry.insert {
                SleepAssessmentEntry(
                    date: date,
                    overallScore: 80,
                    deepScore: 70,
                    lightScore: 60,
                    remScore: 50,
                    awakeScore: 40,
                    durationScore: 90,
                    qualityScore: 85,
                    recoveryScore: 75,
                    deviceID: device.id
                )
            }
            .execute(db)
        }

        let entries = try db.read { db in try SleepAssessmentEntry.all.fetchAll(db) }
        #expect(entries.count == 1)
        let entry = try #require(entries.first)
        #expect(entry.date == date)
        #expect(entry.overallScore == 80)
        #expect(entry.deepScore == 70)
        #expect(entry.lightScore == 60)
        #expect(entry.remScore == 50)
        #expect(entry.awakeScore == 40)
        #expect(entry.durationScore == 90)
        #expect(entry.qualityScore == 85)
        #expect(entry.recoveryScore == 75)
        #expect(entry.deviceID == device.id)
    }

    @Test
    func napEntryRoundTrip() throws {
        let db = try makeDatabase()
        let device = Device(deviceId: "watch-1", name: "My watch")
        let startDate = Date(timeIntervalSince1970: 1_758_499_200)
        let endDate = startDate.addingTimeInterval(1800)
        try db.write { db in
            try Device.insert { device }.execute(db)
            try NapEntry.insert { NapEntry(startDate: startDate, endDate: endDate, deviceID: device.id) }
                .execute(db)
        }

        let entries = try db.read { db in try NapEntry.all.fetchAll(db) }
        #expect(entries.count == 1)
        let entry = try #require(entries.first)
        #expect(entry.startDate == startDate)
        #expect(entry.endDate == endDate)
        #expect(entry.deviceID == device.id)
    }

    @Test
    func sleepDisruptionEntryRoundTrip() throws {
        let db = try makeDatabase()
        let device = Device(deviceId: "watch-1", name: "My watch")
        let date = Date(timeIntervalSince1970: 1_758_499_200)
        try db.write { db in
            try Device.insert { device }.execute(db)
            try SleepDisruptionEntry.insert {
                SleepDisruptionEntry(date: date, severity: 2, overnight: true, deviceID: device.id)
            }
            .execute(db)
        }

        let entries = try db.read { db in try SleepDisruptionEntry.all.fetchAll(db) }
        #expect(entries.count == 1)
        let entry = try #require(entries.first)
        #expect(entry.date == date)
        #expect(entry.severity == 2)
        #expect(entry.overnight == true)
        #expect(entry.deviceID == device.id)
    }

    @Test
    func hrvSummaryEntryRoundTrip() throws {
        let db = try makeDatabase()
        let device = Device(deviceId: "watch-1", name: "My watch")
        let date = Date(timeIntervalSince1970: 1_758_499_200)
        try db.write { db in
            try Device.insert { device }.execute(db)
            try HrvSummaryEntry.insert {
                HrvSummaryEntry(
                    date: date,
                    weeklyAverage: 50,
                    lastNightAverage: 55,
                    baselineLowUpper: 40,
                    baselineBalancedLower: 45,
                    baselineBalancedUpper: 60,
                    deviceID: device.id
                )
            }
            .execute(db)
        }

        let entries = try db.read { db in try HrvSummaryEntry.all.fetchAll(db) }
        #expect(entries.count == 1)
        let entry = try #require(entries.first)
        #expect(entry.date == date)
        #expect(entry.weeklyAverage == 50)
        #expect(entry.lastNightAverage == 55)
        #expect(entry.baselineLowUpper == 40)
        #expect(entry.baselineBalancedLower == 45)
        #expect(entry.baselineBalancedUpper == 60)
        #expect(entry.deviceID == device.id)
    }

    @Test
    func weightAndBloodPressureEntriesRoundTrip() throws {
        let db = try makeDatabase()
        let device = Device(deviceId: "watch-1", name: "My watch")
        let date = Date(timeIntervalSince1970: 1_758_499_200)
        try db.write { db in
            try Device.insert { device }.execute(db)
            try WeightEntry.insert {
                WeightEntry(
                    date: date,
                    weight: 75.5,
                    percentFat: 18.0,
                    bmi: 22.5,
                    muscleMass: 32.0,
                    boneMass: 3.5,
                    deviceID: device.id
                )
            }
            .execute(db)
            try BloodPressureEntry.insert {
                BloodPressureEntry(
                    date: date,
                    systolic: 120,
                    diastolic: 80,
                    meanArterialPressure: 93,
                    heartRate: 60,
                    deviceID: device.id
                )
            }
            .execute(db)
        }

        let weights = try db.read { db in try WeightEntry.all.fetchAll(db) }
        #expect(weights.count == 1)
        let weight = try #require(weights.first)
        #expect(weight.weight == 75.5)
        #expect(weight.bmi == 22.5)
        #expect(weight.deviceID == device.id)

        let pressures = try db.read { db in try BloodPressureEntry.all.fetchAll(db) }
        #expect(pressures.count == 1)
        let pressure = try #require(pressures.first)
        #expect(pressure.systolic == 120)
        #expect(pressure.meanArterialPressure == 93)
        #expect(pressure.deviceID == device.id)
    }

    // MARK: - Constraints (D3)

    @Test
    func duplicateDeviceIdViolatesUniqueConstraint() throws {
        let db = try makeDatabase()
        try db.write { db in
            try Device.insert { Device(deviceId: "watch-1", name: "My watch") }.execute(db)
        }
        do {
            try db.write { db in
                try Device.insert { Device(deviceId: "watch-1", name: "Duplicate") }.execute(db)
            }
            Issue.record("expected a UNIQUE constraint violation on the duplicate deviceId")
        } catch {
            // Expected: the UNIQUE constraint on devices.deviceId rejects the row.
        }
        let devices = try db.read { db in try Device.all.fetchAll(db) }
        #expect(devices.count == 1)
    }

    @Test
    func duplicatePaiScoreDateViolatesUniqueConstraint() throws {
        let db = try makeDatabase()
        let date = Date(timeIntervalSince1970: 1_758_499_200)
        try db.write { db in
            try PaiScore.insert { PaiScore(date: date, value: 42.5) }.execute(db)
        }
        do {
            try db.write { db in
                try PaiScore.insert { PaiScore(date: date, value: 10) }.execute(db)
            }
            Issue.record("expected a UNIQUE constraint violation on the duplicate date")
        } catch {
            // Expected: the UNIQUE constraint on pai_scores.date rejects the row.
        }
        let scores = try db.read { db in try PaiScore.all.fetchAll(db) }
        #expect(scores.count == 1)
    }

    @Test
    func deletingDeviceSetsChildForeignKeysToNull() throws {
        let db = try makeDatabase()
        let device = Device(deviceId: "watch-1", name: "My watch")
        let startDate = Date(timeIntervalSince1970: 1_758_499_200)
        try db.write { db in
            try Device.insert { device }.execute(db)
            let workout = Workout(title: "Morning run", startDate: startDate, deviceID: device.id)
            try Workout.insert { workout }.execute(db)
            try ActivitySample.insert {
                ActivitySample(timestamp: startDate, heartRate: 72, deviceID: device.id)
            }
            .execute(db)
            try WorkoutLap.insert {
                WorkoutLap(startTime: startDate, workoutID: workout.id, deviceID: device.id)
            }
            .execute(db)
        }

        try db.write { db in try Device.delete(device).execute(db) }

        // The device row is gone, the child rows survive with nulled foreign keys.
        let devices = try db.read { db in try Device.all.fetchAll(db) }
        #expect(devices.isEmpty)
        let samples = try db.read { db in try ActivitySample.all.fetchAll(db) }
        #expect(samples.count == 1)
        #expect(samples.first?.deviceID == nil)
        let laps = try db.read { db in try WorkoutLap.all.fetchAll(db) }
        #expect(laps.count == 1)
        #expect(laps.first?.deviceID == nil)
        let workouts = try db.read { db in try Workout.all.fetchAll(db) }
        #expect(workouts.count == 1)
        #expect(workouts.first?.deviceID == nil)
    }
}
