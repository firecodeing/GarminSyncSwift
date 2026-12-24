import Foundation
import Persistence
import SQLiteData
import Testing
@testable import Data
@testable import Domain
@testable import GarminCore

/// The persistence owner is an actor: the tests assert on persisted rows
/// through `withDatabase`, which runs the fetch on the actor and returns
/// only `Sendable` projections — the database queue never leaves it.
struct SyncPersistenceServiceTests {
    private let deviceId = "device-1"
    private let deviceName = "Test Watch"

    private func makeService() throws -> SyncPersistenceService {
        try SyncPersistenceService(database: PersistenceDatabase.makeQueue())
    }

    @Test
    func persistsActivityResult() async throws {
        let service = try makeService()
        try await service.persist(activityResult(), deviceId: deviceId, deviceName: deviceName)

        let deviceIds = try await service.withDatabase { db in
            try Device.all.fetchAll(db).map(\.deviceId)
        }
        #expect(deviceIds == [deviceId])

        let workouts = try await service.withDatabase { db in
            try Workout.all.fetchAll(db).map {
                (
                    title: $0.title,
                    distance: $0.distance,
                    duration: $0.duration,
                    averageHeartRate: $0.averageHeartRate,
                    maxHeartRate: $0.maxHeartRate,
                    calories: $0.calories
                )
            }
        }
        #expect(workouts.count == 1)
        let workout = try #require(workouts.first)
        #expect(workout.title == "Workout")
        #expect(workout.distance == 5_000)
        #expect(workout.duration == 600)
        #expect(workout.averageHeartRate == 150)
        #expect(workout.maxHeartRate == 170)
        #expect(workout.calories == 400)

        let laps = try await service.withDatabase { db in
            let workoutTitles = Dictionary(
                uniqueKeysWithValues: (try Workout.all.fetchAll(db)).map { ($0.id, $0.title) }
            )
            return try WorkoutLap.all.fetchAll(db).map { lap in
                lap.workoutID.flatMap { workoutTitles[$0] }
            }
        }
        #expect(laps == ["Workout"])

        let records = try await service.withDatabase { db in
            let workoutTitles = Dictionary(
                uniqueKeysWithValues: (try Workout.all.fetchAll(db)).map { ($0.id, $0.title) }
            )
            return try ActivityRecord.all.fetchAll(db).map {
                (
                    heartRate: $0.heartRate,
                    cadence: $0.cadence,
                    distance: $0.distance,
                    workout: $0.workoutID.flatMap { workoutTitles[$0] }
                )
            }
        }
        #expect(records.count == 2)
        #expect(records.allSatisfy { $0.workout == "Workout" })
        let firstRecord = try #require(records.first { $0.heartRate == 150 })
        #expect(firstRecord.cadence == 80)
        #expect(firstRecord.distance == 100)
    }

    @Test
    func persistsMonitoringResult() async throws {
        let service = try makeService()
        try await service.persist(monitoringResult(), deviceId: deviceId, deviceName: deviceName)

        let samples = try await service.withDatabase { db in
            try ActivitySample.all.fetchAll(db).map {
                (heartRate: $0.heartRate, activeCalories: $0.activeCalories, steps: $0.steps)
            }
        }
        #expect(samples.count == 1)
        #expect(samples.first?.heartRate == 120)
        #expect(samples.first?.activeCalories == 75)
        #expect(samples.first?.steps == 100)

        let restingHeartRates = try await service.withDatabase { db in
            try RestingHeartRateEntry.all.fetchAll(db).map(\.restingHeartRate)
        }
        #expect(restingHeartRates == [60])

        let metabolicRates = try await service.withDatabase { db in
            try RestingMetabolicRateEntry.all.fetchAll(db).map(\.restingMetabolicRate)
        }
        #expect(metabolicRates == [1_500])

        let stresses = try await service.withDatabase { db in
            try StressSample.all.fetchAll(db).map(\.value)
        }
        #expect(stresses == [40])

        let bodyBatterySamples = try await service.withDatabase { db in
            try BodyBatterySample.all.fetchAll(db).map(\.level)
        }
        #expect(bodyBatterySamples == [80])

        let spo2Samples = try await service.withDatabase { db in
            try Spo2Sample.all.fetchAll(db).map(\.reading)
        }
        #expect(spo2Samples == [97])

        let respirationRates = try await service.withDatabase { db in
            try RespirationRateSample.all.fetchAll(db).map(\.rate)
        }
        #expect(respirationRates == [14.5])

        let hrvSamples = try await service.withDatabase { db in
            try HrvSample.all.fetchAll(db).map(\.value)
        }
        #expect(hrvSamples == [55.5])
    }

    @Test
    func persistsSleepResult() async throws {
        let service = try makeService()
        try await service.persist(sleepResult(), deviceId: deviceId, deviceName: deviceName)

        let sessions = try await service.withDatabase { db in
            try SleepSession.all.fetchAll(db).map {
                (
                    deepDuration: $0.deepDuration,
                    lightDuration: $0.lightDuration,
                    remDuration: $0.remDuration,
                    overallScore: $0.overallScore
                )
            }
        }
        #expect(sessions.count == 1)
        let session = try #require(sessions.first)
        #expect(session.deepDuration == 13_800)
        #expect(session.lightDuration == 7_200)
        #expect(session.remDuration == 0)
        #expect(session.overallScore == 80)

        let assessments = try await service.withDatabase { db in
            try SleepAssessmentEntry.all.fetchAll(db).map(\.overallScore)
        }
        #expect(assessments == [80])

        let napCount = try await service.withDatabase { db in
            try NapEntry.all.fetchAll(db).count
        }
        #expect(napCount == 1)

        let disruptions = try await service.withDatabase { db in
            try SleepDisruptionEntry.all.fetchAll(db).map(\.overnight)
        }
        #expect(disruptions == [true])
    }

    // MARK: - Sleep stage events (moved from the Domain-layer MyDayStatsTests)

    @Test
    func persistSleepStoresEachStageEvent() async throws {
        let service = try SyncPersistenceService(database: PersistenceDatabase.makeQueue())
        try await service.persist(sleepResult(), deviceId: "device-1", deviceName: "Test Watch")

        let events = try await service.withDatabase { db in
            let deviceIds = Dictionary(
                uniqueKeysWithValues: (try Device.all.fetchAll(db)).map { ($0.id, $0.deviceId) }
            )
            return try SleepStageEvent.all.fetchAll(db).map {
                (stage: $0.stage, deviceId: $0.deviceID.flatMap { deviceIds[$0] })
            }
        }
        #expect(events.count == 2)
        #expect(events.map(\.stage).sorted() == ["deep", "light"])
        #expect(events.allSatisfy { $0.deviceId == "device-1" })

        // The SleepSession duration aggregation is unchanged.
        let sessions = try await service.withDatabase { db in
            try SleepSession.all.fetchAll(db).map {
                (
                    deepDuration: $0.deepDuration,
                    lightDuration: $0.lightDuration,
                    remDuration: $0.remDuration,
                    awakeDuration: $0.awakeDuration
                )
            }
        }
        #expect(sessions.count == 1)
        let session = try #require(sessions.first)
        #expect(session.deepDuration == 13_800)
        #expect(session.lightDuration == 7_200)
        #expect(session.remDuration == 0)
        #expect(session.awakeDuration == 0)
    }

    @Test
    func repersistDoesNotDuplicateStageEvents() async throws {
        let service = try SyncPersistenceService(database: PersistenceDatabase.makeQueue())
        try await service.persist(sleepResult(), deviceId: "device-1", deviceName: "Test Watch")
        try await service.persist(sleepResult(), deviceId: "device-1", deviceName: "Test Watch")

        let counts = try await service.withDatabase { db -> [String: Int] in
            var result: [String: Int] = [:]
            result["SleepStageEvent"] = try SleepStageEvent.all.fetchAll(db).count
            result["SleepSession"] = try SleepSession.all.fetchAll(db).count
            return result
        }
        #expect(counts["SleepStageEvent"] == 2)
        #expect(counts["SleepSession"] == 1)
    }

    @Test
    func persistsHrvResult() async throws {
        let service = try makeService()
        try await service.persist(hrvResult(), deviceId: deviceId, deviceName: deviceName)

        let summaries = try await service.withDatabase { db in
            try HrvSummaryEntry.all.fetchAll(db).map(\.weeklyAverage)
        }
        #expect(summaries == [50])

        let hrvSamples = try await service.withDatabase { db in
            try HrvSample.all.fetchAll(db).map(\.value)
        }
        #expect(hrvSamples == [55.5])
    }

    @Test
    func persistsVitalsResult() async throws {
        let service = try makeService()
        try await service.persist(vitalsResult(), deviceId: deviceId, deviceName: deviceName)

        let weights = try await service.withDatabase { db in
            try WeightEntry.all.fetchAll(db).map(\.weight)
        }
        #expect(weights == [75.5])

        let bloodPressures = try await service.withDatabase { db in
            try BloodPressureEntry.all.fetchAll(db).map(\.systolic)
        }
        #expect(bloodPressures == [120])
    }

    @Test
    func repersistDoesNotDuplicateRows() async throws {
        let service = try makeService()
        let results: [FitParseResult] = [
            activityResult(), monitoringResult(), sleepResult(), hrvResult(), vitalsResult(),
        ]
        for result in results {
            try await service.persist(result, deviceId: deviceId, deviceName: deviceName)
            try await service.persist(result, deviceId: deviceId, deviceName: deviceName)
        }

        let counts = try await service.withDatabase { db -> [String: Int] in
            var result: [String: Int] = [:]
            result["Device"] = try Device.all.fetchAll(db).count
            result["Workout"] = try Workout.all.fetchAll(db).count
            result["WorkoutLap"] = try WorkoutLap.all.fetchAll(db).count
            result["ActivityRecord"] = try ActivityRecord.all.fetchAll(db).count
            result["ActivitySample"] = try ActivitySample.all.fetchAll(db).count
            result["RestingHeartRateEntry"] = try RestingHeartRateEntry.all.fetchAll(db).count
            result["RestingMetabolicRateEntry"] = try RestingMetabolicRateEntry.all.fetchAll(db).count
            result["StressSample"] = try StressSample.all.fetchAll(db).count
            result["BodyBatterySample"] = try BodyBatterySample.all.fetchAll(db).count
            result["Spo2Sample"] = try Spo2Sample.all.fetchAll(db).count
            result["RespirationRateSample"] = try RespirationRateSample.all.fetchAll(db).count
            result["HrvSample"] = try HrvSample.all.fetchAll(db).count
            result["SleepSession"] = try SleepSession.all.fetchAll(db).count
            result["SleepAssessmentEntry"] = try SleepAssessmentEntry.all.fetchAll(db).count
            result["NapEntry"] = try NapEntry.all.fetchAll(db).count
            result["SleepDisruptionEntry"] = try SleepDisruptionEntry.all.fetchAll(db).count
            result["HrvSummaryEntry"] = try HrvSummaryEntry.all.fetchAll(db).count
            result["WeightEntry"] = try WeightEntry.all.fetchAll(db).count
            result["BloodPressureEntry"] = try BloodPressureEntry.all.fetchAll(db).count
            return result
        }
        #expect(counts["Device"] == 1)
        #expect(counts["Workout"] == 1)
        #expect(counts["WorkoutLap"] == 1)
        #expect(counts["ActivityRecord"] == 2)
        #expect(counts["ActivitySample"] == 1)
        #expect(counts["RestingHeartRateEntry"] == 1)
        #expect(counts["RestingMetabolicRateEntry"] == 1)
        #expect(counts["StressSample"] == 1)
        #expect(counts["BodyBatterySample"] == 1)
        #expect(counts["Spo2Sample"] == 1)
        #expect(counts["RespirationRateSample"] == 1)
        #expect(counts["HrvSample"] == 2)
        #expect(counts["SleepSession"] == 1)
        #expect(counts["SleepAssessmentEntry"] == 1)
        #expect(counts["NapEntry"] == 1)
        #expect(counts["SleepDisruptionEntry"] == 1)
        #expect(counts["HrvSummaryEntry"] == 1)
        #expect(counts["WeightEntry"] == 1)
        #expect(counts["BloodPressureEntry"] == 1)
    }

    @Test
    func sameTimestampOnDifferentDevicesIsNotDeduplicated() async throws {
        let service = try makeService()
        try await service.persist(vitalsResult(), deviceId: "device-1", deviceName: "Watch One")
        try await service.persist(vitalsResult(), deviceId: "device-2", deviceName: "Watch Two")

        let counts = try await service.withDatabase { db -> [String: Int] in
            var result: [String: Int] = [:]
            result["Device"] = try Device.all.fetchAll(db).count
            result["WeightEntry"] = try WeightEntry.all.fetchAll(db).count
            result["BloodPressureEntry"] = try BloodPressureEntry.all.fetchAll(db).count
            return result
        }
        #expect(counts["Device"] == 2)
        #expect(counts["WeightEntry"] == 2)
        #expect(counts["BloodPressureEntry"] == 2)
    }

    @Test
    func knownDevicesReturnsSendableDTOsSortedByName() async throws {
        let service = try makeService()
        try await service.persist(monitoringResult(), deviceId: "device-2", deviceName: "Zeta Watch")
        try await service.persist(monitoringResult(), deviceId: "device-1", deviceName: "Alpha Watch")

        let devices = await service.knownDevices()

        #expect(devices == [
            DeviceInfo(deviceId: "device-1", name: "Alpha Watch"),
            DeviceInfo(deviceId: "device-2", name: "Zeta Watch"),
        ])
    }

    @Test
    func standaloneRepersistDoesNotDuplicateRows() async throws {
        let service = try makeService()
        try await service.persistStandalone(vitalsResult())
        try await service.persistStandalone(vitalsResult())

        let counts = try await service.withDatabase { db -> (Int, Int, Int) in
            (
                try WeightEntry.all.fetchAll(db).count,
                try BloodPressureEntry.all.fetchAll(db).count,
                try Device.all.fetchAll(db).count
            )
        }
        #expect(counts.0 == 1)
        #expect(counts.1 == 1)
        #expect(counts.2 == 0)
    }

    @Test
    func standaloneRowsAreNotDeduplicatedAgainstDeviceRows() async throws {
        // The standalone nil-device dedup domain is separate from the
        // per-device keys: the same file imports once per domain.
        let service = try makeService()
        try await service.persist(vitalsResult(), deviceId: "device-1", deviceName: "Watch")
        try await service.persistStandalone(vitalsResult())

        let weights = try await service.withDatabase { db in
            try WeightEntry.all.fetchAll(db).map { $0.deviceID == nil }
        }
        #expect(weights.count == 2)
        #expect(weights.contains(true))
        #expect(weights.contains(false))
    }

    private func activityResult() -> FitParseResult {
        let start = Date(timeIntervalSince1970: 1_000_000)
        return .activity(FitActivityData(
            sessions: [FitWorkoutSession(
                startTime: start,
                endTime: start.addingTimeInterval(600),
                sport: nil,
                totalDistance: 5_000,
                totalElapsedTime: 600,
                averageHeartRate: 150,
                maxHeartRate: 170,
                totalCalories: 400
            )],
            records: [
                FitActivityRecord(
                    timestamp: start.addingTimeInterval(60),
                    heartRate: 150,
                    cadence: 80,
                    distance: 100,
                    speed: 2.5,
                    power: 200,
                    altitude: 120,
                    temperature: 20,
                    latitude: 47.5,
                    longitude: 9.7
                ),
                FitActivityRecord(
                    timestamp: start.addingTimeInterval(120),
                    heartRate: 151,
                    cadence: 82,
                    distance: 200,
                    speed: 2.6,
                    power: 210,
                    altitude: 121,
                    temperature: 21,
                    latitude: 47.6,
                    longitude: 9.8
                ),
            ],
            laps: [FitWorkoutLap(
                startTime: start,
                duration: 600,
                distance: 5_000,
                averageHeartRate: 150,
                maxHeartRate: 170
            )],
            sports: [],
            events: [],
            timeInZones: []
        ))
    }

    private func monitoringResult() -> FitParseResult {
        let date = Date(timeIntervalSince1970: 2_000_000)
        return .monitoring(FitMonitoringData(
            samples: [FitMonitoringSample(
                date: date,
                heartRate: 120,
                calories: 10,
                activeCalories: 75,
                steps: 100,
                distance: 50,
                cycles: nil,
                activeTime: 30,
                ascent: 5,
                descent: 5,
                moderateActivityMinutes: 10,
                vigorousActivityMinutes: 5
            )],
            restingHeartRates: [FitRestingHeartRateSample(
                date: date,
                restingHeartRate: 60,
                currentDayRestingHeartRate: 62
            )],
            restingMetabolicRates: [FitRestingMetabolicRateSample(
                date: date,
                restingMetabolicRate: 1_500
            )],
            stresses: [FitStressSample(timestamp: date, value: 40)],
            bodyBatterySamples: [FitBodyBatterySample(timestamp: date, level: 80)],
            spo2Samples: [FitSpo2Sample(timestamp: date, reading: 97, confidence: 90, mode: nil)],
            respirationRateSamples: [FitRespirationRateSample(timestamp: date, rate: 14.5)],
            hrvSamples: [FitHrvSample(timestamp: date, value: 55.5)],
            batterySamples: []
        ))
    }

    private func sleepResult() -> FitParseResult {
        let start = Date(timeIntervalSince1970: 3_000_000)
        return .sleep(FitSleepData(
            session: FitSleepSession(
                inBedStartDate: start,
                inBedEndDate: start.addingTimeInterval(28_800),
                events: [
                    FitSleepEvent(
                        startDate: start.addingTimeInterval(600),
                        endDate: start.addingTimeInterval(14_400),
                        stage: .deep
                    ),
                    FitSleepEvent(
                        startDate: start.addingTimeInterval(14_400),
                        endDate: start.addingTimeInterval(21_600),
                        stage: .light
                    ),
                ]
            ),
            assessments: [FitSleepAssessment(
                date: start,
                overallScore: 80,
                deepScore: 70,
                lightScore: 60,
                remScore: 50,
                awakeScore: 40,
                durationScore: 90,
                qualityScore: 85,
                recoveryScore: 75
            )],
            naps: [FitNap(
                startDate: start.addingTimeInterval(40_000),
                endDate: start.addingTimeInterval(41_800)
            )],
            disruptions: [FitSleepDisruption(date: start, severity: .medium, overnight: true)]
        ))
    }

    private func hrvResult() -> FitParseResult {
        let date = Date(timeIntervalSince1970: 4_000_000)
        return .hrv(FitHrvData(
            summaries: [FitHrvSummary(
                date: date,
                weeklyAverage: 50,
                lastNightAverage: 55,
                baselineLowUpper: 40,
                baselineBalancedLower: 45,
                baselineBalancedUpper: 60
            )],
            hrvSamples: [FitHrvSample(timestamp: date, value: 55.5)]
        ))
    }

    private func vitalsResult() -> FitParseResult {
        let date = Date(timeIntervalSince1970: 5_000_000)
        return .vitals(FitVitalsData(
            weights: [FitWeightSample(
                date: date,
                weight: 75.5,
                percentFat: 20,
                bmi: 24,
                muscleMass: 30,
                boneMass: 3.5
            )],
            bloodPressures: [FitBloodPressureSample(
                date: date,
                systolic: 120,
                diastolic: 80,
                meanArterialPressure: 93,
                heartRate: 70
            )]
        ))
    }
}
