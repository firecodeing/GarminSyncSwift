#if canImport(SwiftData)
import Foundation
import Persistence
import SwiftData
import Testing
@testable import GarminCore
@testable import GarminSyncIos

@MainActor
struct SyncPersistenceServiceTests {
    private let deviceId = "device-1"
    private let deviceName = "Test Watch"

    private func makeService() -> SyncPersistenceService {
        SyncPersistenceService(configuration: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    @Test
    func persistsActivityResult() async throws {
        let service = makeService()
        try await service.persist(activityResult(), deviceId: deviceId, deviceName: deviceName)

        let devices = try service.modelContext.fetch(FetchDescriptor<Device>())
        #expect(devices.count == 1)
        #expect(devices.first?.deviceId == deviceId)

        let workouts = try service.modelContext.fetch(FetchDescriptor<Workout>())
        #expect(workouts.count == 1)
        let workout = try #require(workouts.first)
        #expect(workout.title == "Workout")
        #expect(workout.distance == 5_000)
        #expect(workout.duration == 600)
        #expect(workout.averageHeartRate == 150)
        #expect(workout.maxHeartRate == 170)
        #expect(workout.calories == 400)

        let laps = try service.modelContext.fetch(FetchDescriptor<WorkoutLap>())
        #expect(laps.count == 1)
        #expect(laps.first?.workout?.persistentModelID == workout.persistentModelID)

        let records = try service.modelContext.fetch(FetchDescriptor<ActivityRecord>())
        #expect(records.count == 2)
        #expect(records.allSatisfy { $0.workout?.persistentModelID == workout.persistentModelID })
        let firstRecord = try #require(records.first { $0.heartRate == 150 })
        #expect(firstRecord.cadence == 80)
        #expect(firstRecord.distance == 100)
    }

    @Test
    func persistsMonitoringResult() async throws {
        let service = makeService()
        try await service.persist(monitoringResult(), deviceId: deviceId, deviceName: deviceName)

        let samples = try service.modelContext.fetch(FetchDescriptor<ActivitySample>())
        #expect(samples.count == 1)
        #expect(samples.first?.heartRate == 120)
        #expect(samples.first?.activeCalories == 75)
        #expect(samples.first?.steps == 100)

        let restingHeartRates = try service.modelContext.fetch(FetchDescriptor<RestingHeartRateEntry>())
        #expect(restingHeartRates.count == 1)
        #expect(restingHeartRates.first?.restingHeartRate == 60)

        let metabolicRates = try service.modelContext.fetch(FetchDescriptor<RestingMetabolicRateEntry>())
        #expect(metabolicRates.count == 1)
        #expect(metabolicRates.first?.restingMetabolicRate == 1_500)

        let stresses = try service.modelContext.fetch(FetchDescriptor<StressSample>())
        #expect(stresses.count == 1)
        #expect(stresses.first?.value == 40)

        let bodyBatterySamples = try service.modelContext.fetch(FetchDescriptor<BodyBatterySample>())
        #expect(bodyBatterySamples.count == 1)
        #expect(bodyBatterySamples.first?.level == 80)

        let spo2Samples = try service.modelContext.fetch(FetchDescriptor<Spo2Sample>())
        #expect(spo2Samples.count == 1)
        #expect(spo2Samples.first?.reading == 97)

        let respirationRates = try service.modelContext.fetch(FetchDescriptor<RespirationRateSample>())
        #expect(respirationRates.count == 1)
        #expect(respirationRates.first?.rate == 14.5)

        let hrvSamples = try service.modelContext.fetch(FetchDescriptor<HrvSample>())
        #expect(hrvSamples.count == 1)
        #expect(hrvSamples.first?.value == 55.5)
    }

    @Test
    func persistsSleepResult() async throws {
        let service = makeService()
        try await service.persist(sleepResult(), deviceId: deviceId, deviceName: deviceName)

        let sessions = try service.modelContext.fetch(FetchDescriptor<SleepSession>())
        #expect(sessions.count == 1)
        let session = try #require(sessions.first)
        #expect(session.deepDuration == 13_800)
        #expect(session.lightDuration == 7_200)
        #expect(session.remDuration == 0)
        #expect(session.overallScore == 80)

        let assessments = try service.modelContext.fetch(FetchDescriptor<SleepAssessmentEntry>())
        #expect(assessments.count == 1)
        #expect(assessments.first?.overallScore == 80)

        let naps = try service.modelContext.fetch(FetchDescriptor<NapEntry>())
        #expect(naps.count == 1)

        let disruptions = try service.modelContext.fetch(FetchDescriptor<SleepDisruptionEntry>())
        #expect(disruptions.count == 1)
        #expect(disruptions.first?.overnight == true)
    }

    @Test
    func persistsHrvResult() async throws {
        let service = makeService()
        try await service.persist(hrvResult(), deviceId: deviceId, deviceName: deviceName)

        let summaries = try service.modelContext.fetch(FetchDescriptor<HrvSummaryEntry>())
        #expect(summaries.count == 1)
        #expect(summaries.first?.weeklyAverage == 50)

        let hrvSamples = try service.modelContext.fetch(FetchDescriptor<HrvSample>())
        #expect(hrvSamples.count == 1)
        #expect(hrvSamples.first?.value == 55.5)
    }

    @Test
    func persistsVitalsResult() async throws {
        let service = makeService()
        try await service.persist(vitalsResult(), deviceId: deviceId, deviceName: deviceName)

        let weights = try service.modelContext.fetch(FetchDescriptor<WeightEntry>())
        #expect(weights.count == 1)
        #expect(weights.first?.weight == 75.5)

        let bloodPressures = try service.modelContext.fetch(FetchDescriptor<BloodPressureEntry>())
        #expect(bloodPressures.count == 1)
        #expect(bloodPressures.first?.systolic == 120)
    }

    @Test
    func repersistDoesNotDuplicateRows() async throws {
        let service = makeService()
        let results: [FitParseResult] = [
            activityResult(), monitoringResult(), sleepResult(), hrvResult(), vitalsResult(),
        ]
        for result in results {
            try await service.persist(result, deviceId: deviceId, deviceName: deviceName)
            try await service.persist(result, deviceId: deviceId, deviceName: deviceName)
        }

        #expect(try service.modelContext.fetch(FetchDescriptor<Device>()).count == 1)
        #expect(try service.modelContext.fetch(FetchDescriptor<Workout>()).count == 1)
        #expect(try service.modelContext.fetch(FetchDescriptor<WorkoutLap>()).count == 1)
        #expect(try service.modelContext.fetch(FetchDescriptor<ActivityRecord>()).count == 2)
        #expect(try service.modelContext.fetch(FetchDescriptor<ActivitySample>()).count == 1)
        #expect(try service.modelContext.fetch(FetchDescriptor<RestingHeartRateEntry>()).count == 1)
        #expect(try service.modelContext.fetch(FetchDescriptor<RestingMetabolicRateEntry>()).count == 1)
        #expect(try service.modelContext.fetch(FetchDescriptor<StressSample>()).count == 1)
        #expect(try service.modelContext.fetch(FetchDescriptor<BodyBatterySample>()).count == 1)
        #expect(try service.modelContext.fetch(FetchDescriptor<Spo2Sample>()).count == 1)
        #expect(try service.modelContext.fetch(FetchDescriptor<RespirationRateSample>()).count == 1)
        #expect(try service.modelContext.fetch(FetchDescriptor<HrvSample>()).count == 2)
        #expect(try service.modelContext.fetch(FetchDescriptor<SleepSession>()).count == 1)
        #expect(try service.modelContext.fetch(FetchDescriptor<SleepAssessmentEntry>()).count == 1)
        #expect(try service.modelContext.fetch(FetchDescriptor<NapEntry>()).count == 1)
        #expect(try service.modelContext.fetch(FetchDescriptor<SleepDisruptionEntry>()).count == 1)
        #expect(try service.modelContext.fetch(FetchDescriptor<HrvSummaryEntry>()).count == 1)
        #expect(try service.modelContext.fetch(FetchDescriptor<WeightEntry>()).count == 1)
        #expect(try service.modelContext.fetch(FetchDescriptor<BloodPressureEntry>()).count == 1)
    }

    @Test
    func sameTimestampOnDifferentDevicesIsNotDeduplicated() async throws {
        let service = makeService()
        try await service.persist(vitalsResult(), deviceId: "device-1", deviceName: "Watch One")
        try await service.persist(vitalsResult(), deviceId: "device-2", deviceName: "Watch Two")

        #expect(try service.modelContext.fetch(FetchDescriptor<Device>()).count == 2)
        #expect(try service.modelContext.fetch(FetchDescriptor<WeightEntry>()).count == 2)
        #expect(try service.modelContext.fetch(FetchDescriptor<BloodPressureEntry>()).count == 2)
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
#endif
