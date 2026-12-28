import Foundation
import GarminEntities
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

    // MARK: - resting heart rate entries query

    @Test
    func restingHeartRateEntriesAreDeviceScopedSinceFilteredAndAscending() async throws {
        let service = try makeService()
        let day1 = Date(timeIntervalSince1970: 2_000_000)
        let day2 = day1.addingTimeInterval(86_400)
        let day3 = day2.addingTimeInterval(86_400)
        try await service.persist(
            restingHeartRatesResult([
                FitRestingHeartRateSample(date: day1, restingHeartRate: 52, currentDayRestingHeartRate: 53),
                FitRestingHeartRateSample(date: day2, restingHeartRate: 55, currentDayRestingHeartRate: nil),
                FitRestingHeartRateSample(date: day3, restingHeartRate: nil, currentDayRestingHeartRate: 57),
            ]),
            deviceId: "device-1", deviceName: deviceName
        )
        try await service.persist(
            restingHeartRatesResult([
                FitRestingHeartRateSample(date: day2, restingHeartRate: 70, currentDayRestingHeartRate: 71),
            ]),
            deviceId: "device-2", deviceName: "Other Watch"
        )

        let sinceDay2 = await service.restingHeartRateEntries(deviceId: "device-1", since: day2)

        #expect(sinceDay2.map(\.date) == [day2, day3])
        let second = try #require(sinceDay2.first { $0.date == day2 })
        #expect(second.restingHeartRate == 55)
        #expect(second.currentDayRestingHeartRate == nil)
        let third = try #require(sinceDay2.first { $0.date == day3 })
        #expect(third.restingHeartRate == nil)
        #expect(third.currentDayRestingHeartRate == 57)

        let all = await service.restingHeartRateEntries(deviceId: "device-1", since: day1)
        #expect(all.map(\.date) == [day1, day2, day3])
    }

    @Test
    func restingHeartRateEntriesUnknownDeviceReturnsEmpty() async throws {
        let service = try makeService()

        let entries = await service.restingHeartRateEntries(
            deviceId: "unknown-device",
            since: Date(timeIntervalSince1970: 0)
        )

        #expect(entries.isEmpty)
    }

    // MARK: - latest VO2 Max query

    @Test
    func latestVo2MaxReturnsNewestValuedEstimateWithItsCategory() async throws {
        let service = try makeService()
        let older = Date(timeIntervalSince1970: 6_000_000)
        let newer = older.addingTimeInterval(86_400)
        try await service.persist(
            monitoringResultWithVo2Max([
                FitVo2MaxSample(timestamp: older, vo2Max: 48, category: .generic),
                FitVo2MaxSample(timestamp: newer, vo2Max: 52.5, category: .cycling),
                // Newer than both but without a value: it carries no
                // estimate and must not hide the newest real one.
                FitVo2MaxSample(timestamp: newer.addingTimeInterval(3_600), vo2Max: nil, category: .generic),
            ]),
            deviceId: deviceId, deviceName: deviceName
        )
        // A newer estimate of another device must not leak in.
        try await service.persist(
            monitoringResultWithVo2Max([
                FitVo2MaxSample(timestamp: newer.addingTimeInterval(172_800), vo2Max: 60, category: .cycling),
            ]),
            deviceId: "device-2", deviceName: "Other Watch"
        )

        let latest = await service.latestVo2Max(deviceId: deviceId)

        let entry = try #require(latest)
        #expect(entry.value == 52.5)
        #expect(entry.category == .cycling)
    }

    @Test
    func latestVo2MaxUnknownDeviceReturnsNil() async throws {
        let service = try makeService()

        let entry = await service.latestVo2Max(deviceId: "unknown-device")

        #expect(entry == nil)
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

        let disruptions = try await service.withDatabase { db in
            try SleepDisruptionEntry.all.fetchAll(db).map(\.overnight)
        }
        #expect(disruptions == [true])
    }

    @Test
    func reImportedSleepFileRefreshesSessionTotals() async throws {
        let service = try makeService()
        try await service.persist(sleepResult(), deviceId: deviceId, deviceName: deviceName)

        // A re-sent sleep file carrying the same night plus a trailing REM
        // block: the night's stage events are replaced wholesale with the
        // file's authoritative set, and the session's duration aggregates
        // are recomputed from it.
        let refreshed = sleepResult(extraRemBlock: true)
        try await service.persist(refreshed, deviceId: deviceId, deviceName: deviceName)

        let sessions = try await service.withDatabase { db in
            try SleepSession.all.fetchAll(db).map {
                (deepDuration: $0.deepDuration, lightDuration: $0.lightDuration, remDuration: $0.remDuration)
            }
        }
        #expect(sessions.count == 1)
        let session = try #require(sessions.first)
        #expect(session.deepDuration == 13_800)
        #expect(session.lightDuration == 7_200)
        #expect(session.remDuration == 5_400)

        let stageEventCount = try await service.withDatabase { db in
            try SleepStageEvent.all.fetchAll(db).count
        }
        #expect(stageEventCount == 3)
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

    // MARK: - HRV summary per-day fetch (AC-4)

    @Test
    func hrvSummaryForDayReturnsEntryDatedWithinTheDay() async throws {
        let service = try makeService()
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: Date(timeIntervalSince1970: 4_000_000))
        let entryDate = calendar.date(byAdding: .hour, value: 8, to: day) ?? day
        try await service.persist(hrvResult(date: entryDate), deviceId: deviceId, deviceName: deviceName)

        let summary = await service.hrvSummary(deviceId: deviceId, forDay: day)

        #expect(summary?.lastNightAverage == 55)
        #expect(summary?.weeklyAverage == 50)
        #expect(summary?.baselineBalancedLower == 45)
    }

    @Test
    func hrvSummaryForDayReturnsNilForADifferentDay() async throws {
        let service = try makeService()
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: Date(timeIntervalSince1970: 4_000_000))
        let entryDate = calendar.date(byAdding: .hour, value: 8, to: day) ?? day
        try await service.persist(hrvResult(date: entryDate), deviceId: deviceId, deviceName: deviceName)

        let otherDay = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        let summary = await service.hrvSummary(deviceId: deviceId, forDay: otherDay)

        #expect(summary == nil)
    }

    @Test
    func hrvSummaryForDayReturnsNilWithoutPersistedSummaries() async throws {
        let service = try makeService()
        try await service.persist(activityResult(), deviceId: deviceId, deviceName: deviceName)

        let summary = await service.hrvSummary(deviceId: deviceId, forDay: Date())

        #expect(summary == nil)
    }

    @Test
    func hrvSummaryForDayReturnsTheLatestEntryWithinTheDay() async throws {
        let service = try makeService()
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: Date(timeIntervalSince1970: 4_000_000))
        let morning = calendar.date(byAdding: .hour, value: 7, to: day) ?? day
        let evening = calendar.date(byAdding: .hour, value: 19, to: day) ?? day
        try await service.persist(hrvResult(date: morning), deviceId: deviceId, deviceName: deviceName)
        try await service.persist(
            hrvResult(date: evening, lastNightAverage: 61),
            deviceId: deviceId,
            deviceName: deviceName
        )

        let summary = await service.hrvSummary(deviceId: deviceId, forDay: day)

        #expect(summary?.lastNightAverage == 61)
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

    @Test
    func persistsQ8MonitoringSamplesWithoutDuplicates() async throws {
        let service = try makeService()
        let result = q8MonitoringResult()
        try await service.persist(result, deviceId: deviceId, deviceName: deviceName)
        // A second identical sync creates no duplicate rows (AC19).
        try await service.persist(result, deviceId: deviceId, deviceName: deviceName)

        let counts = try await service.withDatabase { db -> [String: Int] in
            var result: [String: Int] = [:]
            result["Vo2MaxSample"] = try Vo2MaxSample.all.fetchAll(db).count
            result["HillScoreSample"] = try HillScoreSample.all.fetchAll(db).count
            result["TrainingReadinessSample"] = try TrainingReadinessSample.all.fetchAll(db).count
            result["RecoveryTimeSample"] = try RecoveryTimeSample.all.fetchAll(db).count
            result["EnduranceScoreSample"] = try EnduranceScoreSample.all.fetchAll(db).count
            result["FunctionalMetricsSample"] = try FunctionalMetricsSample.all.fetchAll(db).count
            result["TrainingStatusSample"] = try TrainingStatusSample.all.fetchAll(db).count
            result["DiveReadinessSample"] = try DiveReadinessSample.all.fetchAll(db).count
            result["DeviceBatterySampleEntry"] = try DeviceBatterySampleEntry.all.fetchAll(db).count
            return result
        }
        for key in [
            "Vo2MaxSample", "HillScoreSample", "TrainingReadinessSample", "RecoveryTimeSample",
            "EnduranceScoreSample", "FunctionalMetricsSample", "TrainingStatusSample",
            "DiveReadinessSample", "DeviceBatterySampleEntry",
        ] {
            #expect(counts[key] == 1, "expected one \(key) row after two identical syncs")
        }

        let vo2Max = try await service.withDatabase { db in
            try Vo2MaxSample.all.fetchAll(db).map { ($0.vo2Max, $0.category) }
        }
        #expect(vo2Max.count == 1)
        #expect(vo2Max.first?.0 == 52.5)
        #expect(vo2Max.first?.1 == .cycling)

        let status = try await service.withDatabase { db in
            try TrainingStatusSample.all.fetchAll(db).map(\.status)
        }
        #expect(status == [.productive])

        let battery = try await service.withDatabase { db in
            try DeviceBatterySampleEntry.all.fetchAll(db).map(\.level)
        }
        #expect(battery == [77])
    }

    @Test
    func skipsMonitoringSamplesWithMissingRequiredValues() async throws {
        let service = try makeService()
        let date = Date(timeIntervalSince1970: 6_000_000)
        let result: FitParseResult = .monitoring(FitMonitoringData(
            samples: [],
            restingHeartRates: [FitRestingHeartRateSample(
                date: date,
                restingHeartRate: nil,
                currentDayRestingHeartRate: nil
            )],
            restingMetabolicRates: [FitRestingMetabolicRateSample(date: date, restingMetabolicRate: nil)],
            stresses: [FitStressSample(timestamp: date, value: nil)],
            bodyBatterySamples: [],
            spo2Samples: [],
            respirationRateSamples: [FitRespirationRateSample(timestamp: date, rate: nil)],
            hrvSamples: [],
            batterySamples: [FitBatterySample(timestamp: date, capacity: nil)]
        ))
        try await service.persist(result, deviceId: deviceId, deviceName: deviceName)

        let counts = try await service.withDatabase { db -> [String: Int] in
            var result: [String: Int] = [:]
            result["RestingHeartRateEntry"] = try RestingHeartRateEntry.all.fetchAll(db).count
            result["RestingMetabolicRateEntry"] = try RestingMetabolicRateEntry.all.fetchAll(db).count
            result["StressSample"] = try StressSample.all.fetchAll(db).count
            result["RespirationRateSample"] = try RespirationRateSample.all.fetchAll(db).count
            result["DeviceBatterySampleEntry"] = try DeviceBatterySampleEntry.all.fetchAll(db).count
            return result
        }
        for key in [
            "RestingHeartRateEntry", "RestingMetabolicRateEntry", "StressSample",
            "RespirationRateSample", "DeviceBatterySampleEntry",
        ] {
            #expect(counts[key] == 0, "expected no \(key) row for a missing required FIT value")
        }
    }

    @Test
    func persistsQ8SleepDataWithoutDuplicates() async throws {
        let service = try makeService()
        let result = q8SleepResult()
        try await service.persist(result, deviceId: deviceId, deviceName: deviceName)
        try await service.persist(result, deviceId: deviceId, deviceName: deviceName)

        let counts = try await service.withDatabase { db -> [String: Int] in
            var result: [String: Int] = [:]
            result["EstimatedSleepSession"] = try EstimatedSleepSession.all.fetchAll(db).count
            result["EstimatedSleepStageSpan"] = try EstimatedSleepStageSpan.all.fetchAll(db).count
            result["SleepRestlessMomentsSample"] = try SleepRestlessMomentsSample.all.fetchAll(db).count
            result["RawSleepMinute"] = try RawSleepMinute.all.fetchAll(db).count
            return result
        }
        #expect(counts["EstimatedSleepSession"] == 1)
        #expect(counts["EstimatedSleepStageSpan"] == 2)
        #expect(counts["SleepRestlessMomentsSample"] == 1)
        #expect(counts["RawSleepMinute"] == 2)

        let spans = try await service.withDatabase { db in
            try EstimatedSleepStageSpan.all.fetchAll(db).map { ($0.stage, $0.sessionID) }
        }
        #expect(spans.map(\.0) == [.deep, .unknown])
        let sessionIDs = Set(spans.map(\.1))
        #expect(sessionIDs.count == 1)

        let minutes = try await service.withDatabase { db in
            try RawSleepMinute.all.fetchAll(db).map { ($0.kind, $0.movement, $0.heartRate) }
        }
        #expect(minutes.count == 2)
        #expect(minutes.map(\.0) == [.raw, .awake])
        #expect(minutes[0].1 == 5)
        #expect(minutes[0].2 == 60)
        #expect(minutes[1].2 == nil)
    }

    // MARK: - activity_samples upsert-merge (sparse rows upgraded by richer syncs)

    @Test
    func sparseThenRichUpgradesRow() async throws {
        let service = try makeService()
        let date = Date(timeIntervalSince1970: 8_000_000)
        // First sync: a sparse sample at date D (no steps, no heart rate).
        try await service.persist(
            monitoringSamplesResult(samples: [monitoringSample(date: date)]),
            deviceId: deviceId, deviceName: deviceName
        )
        // Second sync: the same date now carries the richer values.
        try await service.persist(
            monitoringSamplesResult(samples: [
                monitoringSample(date: date, heartRate: 120, calories: 10, steps: 300),
            ]),
            deviceId: deviceId, deviceName: deviceName
        )

        let samples = try await service.withDatabase { db in
            try ActivitySample.all.fetchAll(db).map {
                (heartRate: $0.heartRate, steps: $0.steps, calories: $0.calories)
            }
        }
        #expect(samples.count == 1)
        let sample = try #require(samples.first)
        #expect(sample.heartRate == 120)
        #expect(sample.steps == 300)
        #expect(sample.calories == 10)
    }

    @Test
    func richThenSparseKeepsValues() async throws {
        let service = try makeService()
        let date = Date(timeIntervalSince1970: 8_000_000)
        try await service.persist(
            monitoringSamplesResult(samples: [
                monitoringSample(date: date, heartRate: 120, calories: 10, steps: 300),
            ]),
            deviceId: deviceId, deviceName: deviceName
        )
        // A re-sent sparse sample at the same date carries different
        // values: stored non-NULL values are never overwritten.
        try await service.persist(
            monitoringSamplesResult(samples: [
                monitoringSample(date: date, heartRate: 99, steps: 1),
            ]),
            deviceId: deviceId, deviceName: deviceName
        )

        let samples = try await service.withDatabase { db in
            try ActivitySample.all.fetchAll(db).map {
                (heartRate: $0.heartRate, steps: $0.steps, calories: $0.calories)
            }
        }
        #expect(samples.count == 1)
        let sample = try #require(samples.first)
        #expect(sample.heartRate == 120)
        #expect(sample.steps == 300)
        #expect(sample.calories == 10)
    }

    @Test
    func sameBatchSameDateMergesIntoOneRow() async throws {
        let service = try makeService()
        let date = Date(timeIntervalSince1970: 8_000_000)
        // Two same-date samples inside one FitMonitoringData: the sparse
        // one is inserted, the rich one merges into it instead of being
        // dropped.
        let result = monitoringSamplesResult(samples: [
            monitoringSample(date: date),
            monitoringSample(date: date, heartRate: 120, steps: 300),
        ])
        try await service.persist(result, deviceId: deviceId, deviceName: deviceName)

        let samples = try await service.withDatabase { db in
            try ActivitySample.all.fetchAll(db).map {
                (heartRate: $0.heartRate, steps: $0.steps)
            }
        }
        #expect(samples.count == 1)
        let sample = try #require(samples.first)
        #expect(sample.heartRate == 120)
        #expect(sample.steps == 300)
    }

    @Test
    func heartRateSampleInsertsRow() async throws {
        let service = try makeService()
        let date = Date(timeIntervalSince1970: 8_000_000)
        // A heart-rate sample at a date with no existing row inserts an
        // activity_samples row carrying only heartRate.
        let result = monitoringSamplesResult(samples: [], heartRateSamples: [
            FitHeartRateSample(timestamp: date, heartRate: 91),
        ])
        try await service.persist(result, deviceId: deviceId, deviceName: deviceName)

        let samples = try await service.withDatabase { db in
            try ActivitySample.all.fetchAll(db).map {
                (heartRate: $0.heartRate, steps: $0.steps, calories: $0.calories)
            }
        }
        #expect(samples.count == 1)
        let sample = try #require(samples.first)
        #expect(sample.heartRate == 91)
        #expect(sample.steps == nil)
        #expect(sample.calories == nil)
    }

    @Test
    func heartRateSampleFillsExistingSparseRow() async throws {
        let service = try makeService()
        let date = Date(timeIntervalSince1970: 8_000_000)
        try await service.persist(
            monitoringSamplesResult(samples: [monitoringSample(date: date)]),
            deviceId: deviceId, deviceName: deviceName
        )
        // A heart-rate sample at the same date fills heartRate on the
        // existing sparse row.
        let result = monitoringSamplesResult(samples: [], heartRateSamples: [
            FitHeartRateSample(timestamp: date, heartRate: 91),
        ])
        try await service.persist(result, deviceId: deviceId, deviceName: deviceName)

        let samples = try await service.withDatabase { db in
            try ActivitySample.all.fetchAll(db).map { $0.heartRate }
        }
        #expect(samples.count == 1)
        #expect(samples.first == 91)
    }

    @Test
    func identicalReSyncKeepsSingleRow() async throws {
        let service = try makeService()
        let date = Date(timeIntervalSince1970: 8_000_000)
        let result = monitoringSamplesResult(samples: [
            monitoringSample(date: date, heartRate: 120, steps: 300),
        ])
        try await service.persist(result, deviceId: deviceId, deviceName: deviceName)
        try await service.persist(result, deviceId: deviceId, deviceName: deviceName)

        let samples = try await service.withDatabase { db in
            try ActivitySample.all.fetchAll(db).map {
                (heartRate: $0.heartRate, steps: $0.steps)
            }
        }
        #expect(samples.count == 1)
        let sample = try #require(samples.first)
        #expect(sample.heartRate == 120)
        #expect(sample.steps == 300)
    }

    @Test
    func sameTimestampDifferentBucketsCoexistAsSeparateRows() async throws {
        let service = try makeService()
        let date = Date(timeIntervalSince1970: 8_000_000)
        // Same-timestamp records from DIFFERENT activity buckets are
        // distinct raw rows under the (timestamp, activityType) dedupe
        // key: each bucket's cumulative counter survives.
        let result = monitoringSamplesResult(samples: [
            monitoringSample(date: date, activityType: 6, steps: 2729),
            monitoringSample(date: date, activityType: 1, steps: 101),
            monitoringSample(date: date, activityType: 0, steps: 0),
        ])
        try await service.persist(result, deviceId: deviceId, deviceName: deviceName)

        let samples = try await service.withDatabase { db in
            try ActivitySample.all.fetchAll(db).map { (activityType: $0.activityType, steps: $0.steps) }
        }
        #expect(samples.count == 3)
        #expect(samples.contains { $0.activityType == 6 && $0.steps == 2729 })
        #expect(samples.contains { $0.activityType == 1 && $0.steps == 101 })
        #expect(samples.contains { $0.activityType == 0 && $0.steps == 0 })
    }

    @Test
    func reImportOfMultiBucketFileInsertsNoDuplicateRows() async throws {
        let service = try makeService()
        let date = Date(timeIntervalSince1970: 8_000_000)
        let result = monitoringSamplesResult(samples: [
            monitoringSample(date: date, activityType: 6, steps: 2729),
            monitoringSample(date: date, activityType: 1, steps: 101),
        ])
        try await service.persist(result, deviceId: deviceId, deviceName: deviceName)
        try await service.persist(result, deviceId: deviceId, deviceName: deviceName)

        let count = try await service.withDatabase { db in
            try ActivitySample.all.fetchAll(db).count
        }
        #expect(count == 2)
    }

    @Test
    func sameKeyPatchMergesIntoExistingBucketRow() async throws {
        let service = try makeService()
        let date = Date(timeIntervalSince1970: 8_000_000)
        // A richer re-sync of the same (timestamp, bucket) upgrades the
        // row's NULL columns instead of inserting a duplicate row.
        try await service.persist(
            monitoringSamplesResult(samples: [monitoringSample(date: date, activityType: 6)]),
            deviceId: deviceId, deviceName: deviceName
        )
        try await service.persist(
            monitoringSamplesResult(samples: [
                monitoringSample(date: date, activityType: 6, heartRate: 120, steps: 300),
            ]),
            deviceId: deviceId, deviceName: deviceName
        )

        let samples = try await service.withDatabase { db in
            try ActivitySample.all.fetchAll(db).map { (heartRate: $0.heartRate, steps: $0.steps) }
        }
        #expect(samples.count == 1)
        let sample = try #require(samples.first)
        #expect(sample.heartRate == 120)
        #expect(sample.steps == 300)
    }

    private func monitoringSample(
        date: Date,
        activityType: Int? = nil,
        heartRate: UInt8? = nil,
        calories: UInt16? = nil,
        activeCalories: UInt16? = nil,
        steps: UInt32? = nil,
        distance: Double? = nil,
        cycles: Double? = nil,
        activeTime: Double? = nil,
        ascent: Double? = nil,
        descent: Double? = nil,
        moderateActivityMinutes: UInt16? = nil,
        vigorousActivityMinutes: UInt16? = nil
    ) -> FitMonitoringSample {
        FitMonitoringSample(
            date: date,
            activityType: activityType,
            heartRate: heartRate,
            calories: calories,
            activeCalories: activeCalories,
            steps: steps,
            distance: distance,
            cycles: cycles,
            activeTime: activeTime,
            ascent: ascent,
            descent: descent,
            moderateActivityMinutes: moderateActivityMinutes,
            vigorousActivityMinutes: vigorousActivityMinutes
        )
    }

    private func monitoringSamplesResult(
        samples: [FitMonitoringSample],
        heartRateSamples: [FitHeartRateSample] = []
    ) -> FitParseResult {
        .monitoring(FitMonitoringData(
            samples: samples,
            restingHeartRates: [],
            restingMetabolicRates: [],
            stresses: [],
            bodyBatterySamples: [],
            spo2Samples: [],
            respirationRateSamples: [],
            hrvSamples: [],
            batterySamples: [],
            heartRateSamples: heartRateSamples
        ))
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

    private func restingHeartRatesResult(_ samples: [FitRestingHeartRateSample]) -> FitParseResult {
        .monitoring(FitMonitoringData(
            samples: [],
            restingHeartRates: samples,
            restingMetabolicRates: [],
            stresses: [],
            bodyBatterySamples: [],
            spo2Samples: [],
            respirationRateSamples: [],
            hrvSamples: [],
            batterySamples: []
        ))
    }

    private func monitoringResult() -> FitParseResult {
        let date = Date(timeIntervalSince1970: 2_000_000)
        return .monitoring(FitMonitoringData(
            samples: [FitMonitoringSample(
                date: date,
                activityType: nil,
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

    private func sleepResult(extraRemBlock: Bool = false) -> FitParseResult {
        let start = Date(timeIntervalSince1970: 3_000_000)
        var events = [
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
        if extraRemBlock {
            events.append(
                FitSleepEvent(
                    startDate: start.addingTimeInterval(21_600),
                    endDate: start.addingTimeInterval(27_000),
                    stage: .rem
                )
            )
        }
        return .sleep(FitSleepData(
            session: FitSleepSession(
                inBedStartDate: start,
                inBedEndDate: start.addingTimeInterval(28_800),
                events: events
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
            disruptions: [FitSleepDisruption(date: start, severity: .medium, overnight: true)]
        ))
    }

    private func hrvResult(
        date: Date = Date(timeIntervalSince1970: 4_000_000),
        lastNightAverage: Double = 55
    ) -> FitParseResult {
        .hrv(FitHrvData(
            summaries: [FitHrvSummary(
                date: date,
                weeklyAverage: 50,
                lastNightAverage: lastNightAverage,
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

    private func monitoringResultWithVo2Max(_ vo2MaxSamples: [FitVo2MaxSample]) -> FitParseResult {
        .monitoring(FitMonitoringData(
            samples: [],
            restingHeartRates: [],
            restingMetabolicRates: [],
            stresses: [],
            bodyBatterySamples: [],
            spo2Samples: [],
            respirationRateSamples: [],
            hrvSamples: [],
            batterySamples: [],
            vo2MaxSamples: vo2MaxSamples
        ))
    }

    private func q8MonitoringResult() -> FitParseResult {
        let date = Date(timeIntervalSince1970: 6_000_000)
        return .monitoring(FitMonitoringData(
            samples: [],
            restingHeartRates: [],
            restingMetabolicRates: [],
            stresses: [],
            bodyBatterySamples: [],
            spo2Samples: [],
            respirationRateSamples: [],
            hrvSamples: [],
            batterySamples: [FitBatterySample(timestamp: date, capacity: 77)],
            vo2MaxSamples: [FitVo2MaxSample(timestamp: date, vo2Max: 52.5, category: .cycling)],
            hillScores: [FitHillScoreSample(
                timestamp: date, hillEndurance: 10, hillScore: 20, hillStrength: 30, level: 2
            )],
            trainingReadinessSamples: [FitTrainingReadinessSample(
                timestamp: date, trainingReadiness: 70, level: 3
            )],
            recoveryTimeSamples: [FitRecoveryTimeSample(timestamp: date, recoveryMinutes: 24)],
            enduranceScoreSamples: [FitEnduranceScoreSample(
                timestamp: date, enduranceScore: 80, level: 4
            )],
            functionalMetricsSamples: [FitFunctionalMetricsSample(
                timestamp: date,
                cyclingLactateThresholdHr: 150,
                functionalThresholdPower: 250,
                runningLactateThresholdHr: 160,
                runningThresholdPower: 280
            )],
            trainingStatusSamples: [FitTrainingStatusSample(timestamp: date, status: .productive)],
            diveReadinessSamples: [FitDiveReadinessSample(timestamp: date, diveReadiness: 90)]
        ))
    }

    private func q8SleepResult() -> FitParseResult {
        let start = Date(timeIntervalSince1970: 7_000_000)
        let session = FitEstimatedSleepSession(
            onset: start,
            end: start.addingTimeInterval(28_800),
            inProgress: false,
            stages: [
                FitEstimatedSleepStageSpan(
                    start: start, end: start.addingTimeInterval(3_600), stage: .deep
                ),
                FitEstimatedSleepStageSpan(
                    start: start.addingTimeInterval(3_600),
                    end: start.addingTimeInterval(7_200),
                    stage: .unknown
                ),
            ],
            sleepMinutes: 420,
            awakeMinutes: 30,
            unknownMinutes: 10,
            deepThreshold: 0.6,
            remThreshold: 0.5
        )
        return .sleep(FitSleepData(
            session: nil,
            assessments: [],
            disruptions: [],
            rawMinutes: [
                FitRawSleepMinute(time: start, kind: .raw, movement: 5, heartRate: 60),
                FitRawSleepMinute(time: start.addingTimeInterval(60), kind: .awake, movement: 0, heartRate: nil),
            ],
            estimatedSessions: [session],
            restlessMoments: [FitSleepRestlessMomentsSample(timestamp: start, restlessMomentsCount: 3)]
        ))
    }
}
