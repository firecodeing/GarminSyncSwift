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
                SleepStageEvent(startDate: startDate, endDate: endDate, stage: .deep, deviceID: device.id)
            }
            .execute(db)
        }

        let events = try db.read { db in try SleepStageEvent.all.fetchAll(db) }
        #expect(events.count == 1)
        let event = try #require(events.first)
        #expect(event.startDate == startDate)
        #expect(event.endDate == endDate)
        #expect(event.stage == .deep)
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

    @Test
    func deviceBatterySampleEntryRoundTrip() throws {
        let db = try makeDatabase()
        let device = Device(deviceId: "watch-1", name: "My watch")
        let timestamp = Date(timeIntervalSince1970: 1_758_499_200)
        try db.write { db in
            try Device.insert { device }.execute(db)
            try DeviceBatterySampleEntry.insert {
                DeviceBatterySampleEntry(timestamp: timestamp, level: 82, deviceID: device.id)
            }
            .execute(db)
        }

        let samples = try db.read { db in try DeviceBatterySampleEntry.all.fetchAll(db) }
        #expect(samples.count == 1)
        let sample = try #require(samples.first)
        #expect(sample.timestamp == timestamp)
        #expect(sample.level == 82)
        #expect(sample.deviceID == device.id)
    }

    @Test
    func goalEntryTypeEnumRoundTrip() throws {
        let db = try makeDatabase()
        let device = Device(deviceId: "watch-1", name: "My watch")
        try db.write { db in
            try Device.insert { device }.execute(db)
            try GoalEntry.insert {
                GoalEntry(type: .steps, value: 10_000, recurrence: 1, enabled: true, deviceID: device.id)
            }
            .execute(db)
        }

        let entries = try db.read { db in try GoalEntry.all.fetchAll(db) }
        #expect(entries.count == 1)
        let entry = try #require(entries.first)
        #expect(entry.type == .steps)
        #expect(entry.type.rawValue == 4)
        #expect(entry.value == 10_000)
        #expect(entry.deviceID == device.id)
    }

    @Test
    func q8TablesRoundTrip() throws {
        let db = try makeDatabase()
        let device = Device(deviceId: "watch-1", name: "My watch")
        let timestamp = Date(timeIntervalSince1970: 1_758_499_200)
        try db.write { db in
            try Device.insert { device }.execute(db)
            try Vo2MaxSample.insert {
                Vo2MaxSample(timestamp: timestamp, vo2Max: 52.5, category: .cycling, deviceID: device.id)
            }
            .execute(db)
            try HillScoreSample.insert {
                HillScoreSample(
                    timestamp: timestamp, hillEndurance: 10, hillScore: 20, hillStrength: 30, level: 2,
                    deviceID: device.id
                )
            }
            .execute(db)
            try TrainingReadinessSample.insert {
                TrainingReadinessSample(timestamp: timestamp, trainingReadiness: 70, level: 3, deviceID: device.id)
            }
            .execute(db)
            try RecoveryTimeSample.insert {
                RecoveryTimeSample(timestamp: timestamp, recoveryMinutes: 24, deviceID: device.id)
            }
            .execute(db)
            try EnduranceScoreSample.insert {
                EnduranceScoreSample(timestamp: timestamp, enduranceScore: 80, level: 4, deviceID: device.id)
            }
            .execute(db)
            try FunctionalMetricsSample.insert {
                FunctionalMetricsSample(
                    timestamp: timestamp,
                    cyclingLactateThresholdHr: 150,
                    functionalThresholdPower: 250,
                    runningLactateThresholdHr: 160,
                    runningThresholdPower: 280,
                    deviceID: device.id
                )
            }
            .execute(db)
            try TrainingStatusSample.insert {
                TrainingStatusSample(timestamp: timestamp, status: .productive, deviceID: device.id)
            }
            .execute(db)
            try DiveReadinessSample.insert {
                DiveReadinessSample(timestamp: timestamp, diveReadiness: 90, deviceID: device.id)
            }
            .execute(db)
            let session = EstimatedSleepSession(
                onset: timestamp,
                end: timestamp.addingTimeInterval(28_800),
                inProgress: false,
                sleepMinutes: 420,
                awakeMinutes: 30,
                unknownMinutes: 10,
                deepThreshold: 0.6,
                remThreshold: 0.5,
                deviceID: device.id
            )
            try EstimatedSleepSession.insert { session }.execute(db)
            try EstimatedSleepStageSpan.insert {
                EstimatedSleepStageSpan(
                    sessionID: session.id,
                    startDate: timestamp,
                    endDate: timestamp.addingTimeInterval(3600),
                    stage: .deep
                )
            }
            .execute(db)
            try SleepRestlessMomentsSample.insert {
                SleepRestlessMomentsSample(timestamp: timestamp, restlessMomentsCount: 3, deviceID: device.id)
            }
            .execute(db)
            try RawSleepMinute.insert {
                RawSleepMinute(time: timestamp, kind: .awake, movement: 12.5, heartRate: 62, deviceID: device.id)
            }
            .execute(db)
        }

        let vo2Max = try db.read { db in try Vo2MaxSample.all.fetchAll(db) }
        #expect(vo2Max.count == 1)
        #expect(try #require(vo2Max.first).category == .cycling)
        #expect(try #require(vo2Max.first).vo2Max == 52.5)

        let hillScores = try db.read { db in try HillScoreSample.all.fetchAll(db) }
        #expect(hillScores.count == 1)
        #expect(try #require(hillScores.first).hillScore == 20)

        let readiness = try db.read { db in try TrainingReadinessSample.all.fetchAll(db) }
        #expect(readiness.count == 1)
        #expect(try #require(readiness.first).trainingReadiness == 70)

        let recovery = try db.read { db in try RecoveryTimeSample.all.fetchAll(db) }
        #expect(recovery.count == 1)
        #expect(try #require(recovery.first).recoveryMinutes == 24)

        let endurance = try db.read { db in try EnduranceScoreSample.all.fetchAll(db) }
        #expect(endurance.count == 1)
        #expect(try #require(endurance.first).enduranceScore == 80)

        let functional = try db.read { db in try FunctionalMetricsSample.all.fetchAll(db) }
        #expect(functional.count == 1)
        #expect(try #require(functional.first).functionalThresholdPower == 250)

        let status = try db.read { db in try TrainingStatusSample.all.fetchAll(db) }
        #expect(status.count == 1)
        #expect(try #require(status.first).status == .productive)
        #expect(try #require(status.first).status?.rawValue == 7)

        let dive = try db.read { db in try DiveReadinessSample.all.fetchAll(db) }
        #expect(dive.count == 1)
        #expect(try #require(dive.first).diveReadiness == 90)

        let sessions = try db.read { db in try EstimatedSleepSession.all.fetchAll(db) }
        #expect(sessions.count == 1)
        let session = try #require(sessions.first)
        #expect(session.sleepMinutes == 420)
        #expect(session.inProgress == false)
        #expect(session.deepThreshold == 0.6)

        let spans = try db.read { db in try EstimatedSleepStageSpan.all.fetchAll(db) }
        #expect(spans.count == 1)
        let span = try #require(spans.first)
        #expect(span.stage == .deep)
        #expect(span.stage.rawValue == 2)
        #expect(span.sessionID == session.id)

        let restless = try db.read { db in try SleepRestlessMomentsSample.all.fetchAll(db) }
        #expect(restless.count == 1)
        #expect(try #require(restless.first).restlessMomentsCount == 3)

        let minutes = try db.read { db in try RawSleepMinute.all.fetchAll(db) }
        #expect(minutes.count == 1)
        let minute = try #require(minutes.first)
        #expect(minute.kind == .awake)
        #expect(minute.kind.rawValue == 1)
        #expect(minute.movement == 12.5)
        #expect(minute.heartRate == 62)
    }

    // MARK: - Schema definition

    @Test
    func schemaCreationIsIdempotentOnSameFile() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("persistence-tests-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: url) }

        // Two `makeQueue(path:)` calls on the same file path both succeed:
        // every statement is `.ifNotExists` (N1).
        let first = try PersistenceDatabase.makeQueue(path: url.path)
        let second = try PersistenceDatabase.makeQueue(path: url.path)
        _ = first
        _ = second

        let tables = try second.read { db in
            try String.fetchAll(
                db,
                sql: "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name"
            )
        }
        #expect(tables.count == 38)
    }

    @Test
    func sqliteMasterListsExactlyTheFinalSchema() throws {
        let db = try makeDatabase()
        let tables = try db.read { db in
            try String.fetchAll(
                db,
                sql: "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name"
            )
        }
        let expectedTables: Set = [
            "activity_records", "activity_samples", "battery_samples", "blood_pressure_entries",
            "body_battery_samples", "device_registration", "devices", "dive_readiness_samples",
            "endurance_score_samples", "estimated_sleep_sessions", "estimated_sleep_stage_spans",
            "functional_metrics_samples", "goal_entries", "hill_score_samples", "hrv_samples",
            "hrv_summary_entries", "hr_zone_configs", "pai_scores", "raw_sleep_minutes",
            "recovery_time_samples", "respiration_rate_samples", "resting_heart_rate_entries",
            "resting_metabolic_rate_entries", "sleep_assessment_entries", "sleep_disruption_entries",
            "sleep_restless_moments", "sleep_sessions", "sleep_stage_events", "spo2_samples",
            "stress_samples", "training_readiness_samples", "training_status_samples",
            "user_profile_entries", "vo2_max_samples", "weight_entries", "workout_laps",
            "workout_time_in_zones", "workouts",
        ]
        #expect(Set(tables) == expectedTables)
        #expect(tables.count == 38)
        #expect(!tables.contains("nap_entries"))

        let indexes = try db.read { db in
            try String.fetchAll(
                db,
                sql: """
                SELECT name FROM sqlite_master
                WHERE type = 'index' AND name NOT LIKE 'sqlite_autoindex%'
                ORDER BY name
                """
            )
        }
        let expectedIndexes: Set = [
            "idx_activity_records_device_id_timestamp", "idx_activity_samples_device_id_timestamp",
            "idx_battery_samples_device_id_timestamp", "idx_blood_pressure_entries_device_id_date",
            "idx_body_battery_samples_device_id_timestamp", "idx_dive_readiness_samples_device_id_timestamp",
            "idx_endurance_score_samples_device_id_timestamp",
            "idx_estimated_sleep_sessions_device_id_onset", "idx_estimated_sleep_stage_spans_session_id",
            "idx_functional_metrics_samples_device_id_timestamp", "idx_hrv_samples_device_id_timestamp",
            "idx_hrv_summary_entries_device_id_date", "idx_hill_score_samples_device_id_timestamp",
            "idx_pai_scores_device_id_date", "idx_raw_sleep_minutes_device_id_time",
            "idx_recovery_time_samples_device_id_timestamp",
            "idx_respiration_rate_samples_device_id_timestamp",
            "idx_resting_heart_rate_entries_device_id_date",
            "idx_resting_metabolic_rate_entries_device_id_date",
            "idx_sleep_assessment_entries_device_id_date", "idx_sleep_disruption_entries_device_id_date",
            "idx_sleep_restless_moments_device_id_timestamp", "idx_sleep_sessions_device_id_start_date",
            "idx_sleep_stage_events_device_id_start_date", "idx_spo2_samples_device_id_timestamp",
            "idx_stress_samples_device_id_timestamp", "idx_training_readiness_samples_device_id_timestamp",
            "idx_training_status_samples_device_id_timestamp", "idx_vo2_max_samples_device_id_timestamp",
            "idx_weight_entries_device_id_date", "idx_workout_laps_workout_id",
            "idx_workout_time_in_zones_device_id_timestamp", "idx_workouts_device_id_start_date",
        ]
        #expect(Set(indexes) == expectedIndexes)
        #expect(indexes.count == 33)
        #expect(!indexes.contains("idx_nap_entries_device_id_start_date"))
    }

    @Test
    func foreignKeysAreEnabled() throws {
        let db = try makeDatabase()
        let enabled = try db.read { db in
            try Int.fetchOne(db, sql: "PRAGMA foreign_keys")
        }
        #expect(enabled == 1)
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

    // MARK: - Required columns (DM3) and the resting-HR CHECK (DM4)

    @Test
    func activityTypeColumnIsAddedToAnExistingStore() throws {
        // A store created by an older binary has activity_samples without
        // the activityType column. Opening it through makeQueue applies the
        // additive migration: the column appears, existing rows read it as
        // NULL (the NOT_MEASURED bucket).
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent("persistence-migration-test-\(UUID().uuidString).sqlite")
            .path
        defer { try? FileManager.default.removeItem(atPath: path) }
        let oldQueue = try DatabaseQueue(path: path)
        try oldQueue.write { db in
            // The complete activity_samples schema of the older binary:
            // every column except the newly added activityType.
            try db.execute(
                sql: """
                CREATE TABLE activity_samples (
                    id TEXT PRIMARY KEY,
                    timestamp TEXT NOT NULL,
                    heartRate INTEGER,
                    calories REAL,
                    activeCalories INTEGER,
                    steps INTEGER,
                    distance REAL,
                    activeTime REAL,
                    cycles REAL,
                    ascent REAL,
                    descent REAL,
                    moderateActivityMinutes INTEGER,
                    vigorousActivityMinutes INTEGER,
                    deviceID TEXT
                ) STRICT
                """
            )
            try db.execute(
                // swiftlint:disable:next line_length long SQL string
                sql: "INSERT INTO activity_samples (id, timestamp) VALUES ('3F2504E0-4F89-41D3-9A0C-0305E82C3301', '2025-01-01 00:00:00.000')"
            )
        }

        let queue = try PersistenceDatabase.makeQueue(path: path)
        try queue.read { db in
            let columns = try String.fetchAll(
                db,
                sql: "SELECT name FROM pragma_table_info('activity_samples')"
            )
            #expect(columns.contains("activityType"))
            let samples = try ActivitySample.all.fetchAll(db)
            #expect(samples.count == 1)
            #expect(samples.first?.activityType == nil)
        }
    }

    @Test
    func requiredColumnsRejectNull() throws {
        let db = try makeDatabase()
        let statements = [
            "INSERT INTO stress_samples (id, timestamp, value) VALUES ('x1', '2025-01-01', NULL)",
            "INSERT INTO hrv_samples (id, timestamp, value) VALUES ('x2', '2025-01-01', NULL)",
            "INSERT INTO respiration_rate_samples (id, timestamp, rate) VALUES ('x3', '2025-01-01', NULL)",
            """
            INSERT INTO resting_metabolic_rate_entries (id, date, restingMetabolicRate)
            VALUES ('x4', '2025-01-01', NULL)
            """,
            "INSERT INTO battery_samples (id, timestamp, level) VALUES ('x5', '2025-01-01', NULL)",
        ]
        for statement in statements {
            do {
                try db.write { db in try db.execute(sql: statement) }
                Issue.record("expected a NOT NULL constraint violation: \(statement)")
            } catch {
                // Expected: the NOT NULL column rejects the row.
            }
        }
    }

    @Test
    func restingHeartRateCheckRejectsBothNull() throws {
        let db = try makeDatabase()
        do {
            try db.write { db in
                try db.execute(
                    sql: """
                    INSERT INTO resting_heart_rate_entries (id, date, restingHeartRate, currentDayRestingHeartRate)
                    VALUES ('x6', '2025-01-01', NULL, NULL)
                    """
                )
            }
            Issue.record("expected the at-least-one CHECK constraint to reject a both-null insert")
        } catch {
            // Expected: the CHECK constraint rejects the row.
        }
    }

    @Test
    func deletingEstimatedSleepSessionCascadesToSpans() throws {
        let db = try makeDatabase()
        let timestamp = Date(timeIntervalSince1970: 1_758_499_200)
        var sessionID: EstimatedSleepSession.ID?
        try db.write { db in
            let session = EstimatedSleepSession(onset: timestamp, end: timestamp.addingTimeInterval(28_800))
            try EstimatedSleepSession.insert { session }.execute(db)
            sessionID = session.id
            try EstimatedSleepStageSpan.insert {
                EstimatedSleepStageSpan(
                    sessionID: session.id,
                    startDate: timestamp,
                    endDate: timestamp.addingTimeInterval(3600),
                    stage: .rem
                )
            }
            .execute(db)
        }
        guard let id = sessionID else {
            Issue.record("session id missing")
            return
        }
        try db.write { db in
            guard let session = try EstimatedSleepSession.where { $0.id.eq(id) }.fetchOne(db) else {
                return
            }
            try EstimatedSleepSession.delete(session).execute(db)
        }

        let spans = try db.read { db in try EstimatedSleepStageSpan.all.fetchAll(db) }
        #expect(spans.isEmpty)
    }
}
