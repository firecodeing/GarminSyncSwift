import Foundation

#if canImport(SwiftData)
import GarminCore
import Persistence
import SwiftData

@available(iOS 17, *)
@MainActor
final class SyncPersistenceService {
    private let modelContainer: ModelContainer
    private let modelContext: ModelContext
    private let healthKitRepository: (any HealthKitRepository)?

    init(healthKitRepository: (any HealthKitRepository)? = nil) {
        do {
            let configuration = ModelConfiguration()
            modelContainer = try ModelContainer(
                for: Device.self, ActivitySample.self, Workout.self, SleepSession.self, PaiScore.self,
                ActivityRecord.self, WorkoutLap.self, StressSample.self, BodyBatterySample.self,
                Spo2Sample.self, RespirationRateSample.self, HrvSample.self, RestingHeartRateEntry.self,
                RestingMetabolicRateEntry.self, SleepAssessmentEntry.self, NapEntry.self,
                SleepDisruptionEntry.self, HrvSummaryEntry.self, WeightEntry.self, BloodPressureEntry.self,
                migrationPlan: PersistenceMigrationPlan.self,
                configurations: configuration
            )
            modelContext = ModelContext(modelContainer)
        } catch {
            fatalError("Failed to create ModelContainer: \(error)")
        }
        self.healthKitRepository = healthKitRepository
    }

    /// Persists the parsed content of a downloaded FIT file.
    func persist(_ result: FitParseResult, deviceId: String, deviceName: String) async {
        guard let device = findOrCreateDevice(deviceId: deviceId, deviceName: deviceName) else { return }
        switch result {
        case .activity(let data):
            persistActivity(data, device: device)
        case .monitoring(let data):
            persistMonitoring(data, device: device)
        case .sleep(let data):
            persistSleep(data, device: device)
        case .hrv(let data):
            persistHrv(data, device: device)
        case .vitals(let data):
            persistVitals(data, device: device)
        }
        try? modelContext.save()
    }

    private func persistActivity(_ data: FitActivityData, device: Device) {
        var sessions: [FitWorkoutSession] = []
        var workouts: [Workout] = []
        for session in data.sessions {
            guard let startDate = session.startTime ?? session.endTime else { continue }
            let workout = Workout(
                title: session.sportName ?? "Workout",
                startDate: startDate,
                sport: session.sportName,
                endDate: session.endTime,
                distance: session.totalDistance,
                duration: session.totalElapsedTime,
                averageHeartRate: session.averageHeartRate.map { Int($0) },
                maxHeartRate: session.maxHeartRate.map { Int($0) },
                calories: session.totalCalories.map { Int($0) },
                device: device
            )
            modelContext.insert(workout)
            sessions.append(session)
            workouts.append(workout)
        }
        for lap in data.laps {
            modelContext.insert(WorkoutLap(
                startTime: lap.startTime,
                duration: lap.duration,
                distance: lap.distance,
                averageHeartRate: lap.averageHeartRate.map { Int($0) },
                maxHeartRate: lap.maxHeartRate.map { Int($0) },
                workout: Self.matchingWorkout(date: lap.startTime, sessions: sessions, workouts: workouts),
                device: device
            ))
        }
        for record in data.records {
            guard let timestamp = record.timestamp else { continue }
            modelContext.insert(ActivityRecord(
                timestamp: timestamp,
                heartRate: record.heartRate.map { Int($0) },
                cadence: record.cadence.map { Int($0) },
                distance: record.distance,
                speed: record.speed,
                power: record.power.map { Int($0) },
                altitude: record.altitude,
                temperature: record.temperature.map { Int($0) },
                latitude: record.latitude,
                longitude: record.longitude,
                workout: Self.matchingWorkout(date: timestamp, sessions: sessions, workouts: workouts),
                device: device
            ))
        }
    }

    /// Links a lap or record to the workout of the session whose time range
    /// contains it, falling back to the only workout when there is just one.
    private static func matchingWorkout(
        date: Date?,
        sessions: [FitWorkoutSession],
        workouts: [Workout]
    ) -> Workout? {
        if let date {
            for (index, session) in sessions.enumerated() {
                if let start = session.startTime, date < start { continue }
                if let end = session.endTime, date > end { continue }
                return workouts[index]
            }
        }
        return workouts.count == 1 ? workouts.first : nil
    }

    private func persistMonitoring(_ data: FitMonitoringData, device: Device) {
        for sample in data.samples {
            guard let date = sample.date else { continue }
            modelContext.insert(ActivitySample(
                timestamp: date,
                heartRate: sample.heartRate.map { Int($0) },
                calories: sample.calories.map { Double($0) },
                steps: sample.steps.map { Int($0) },
                distance: sample.distance,
                activeTime: sample.activeTime,
                cycles: sample.cycles,
                ascent: sample.ascent,
                descent: sample.descent,
                moderateActivityMinutes: sample.moderateActivityMinutes.map { Int($0) },
                vigorousActivityMinutes: sample.vigorousActivityMinutes.map { Int($0) },
                device: device
            ))
        }
        for sample in data.restingHeartRates {
            guard let date = sample.date else { continue }
            modelContext.insert(RestingHeartRateEntry(
                date: date,
                restingHeartRate: sample.restingHeartRate.map { Int($0) },
                currentDayRestingHeartRate: sample.currentDayRestingHeartRate.map { Int($0) },
                device: device
            ))
        }
        for sample in data.restingMetabolicRates {
            guard let date = sample.date else { continue }
            modelContext.insert(RestingMetabolicRateEntry(
                date: date,
                restingMetabolicRate: sample.restingMetabolicRate.map { Int($0) },
                device: device
            ))
        }
        for sample in data.stresses {
            guard let timestamp = sample.timestamp else { continue }
            modelContext.insert(StressSample(
                timestamp: timestamp,
                value: sample.value.map { Int($0) },
                device: device
            ))
        }
        for sample in data.bodyBatterySamples {
            guard let timestamp = sample.timestamp else { continue }
            modelContext.insert(BodyBatterySample(timestamp: timestamp, level: sample.level, device: device))
        }
        for sample in data.spo2Samples {
            guard let timestamp = sample.timestamp else { continue }
            modelContext.insert(Spo2Sample(
                timestamp: timestamp,
                reading: sample.reading.map { Int($0) },
                confidence: sample.confidence.map { Int($0) },
                mode: sample.mode.map { String(describing: $0) },
                device: device
            ))
        }
        for sample in data.respirationRateSamples {
            guard let timestamp = sample.timestamp else { continue }
            modelContext.insert(RespirationRateSample(timestamp: timestamp, rate: sample.rate, device: device))
        }
        for sample in data.hrvSamples {
            guard let timestamp = sample.timestamp, let value = sample.value else { continue }
            modelContext.insert(HrvSample(timestamp: timestamp, value: value, device: device))
        }
        // Battery samples are parsed but not persisted: the plan defines no
        // SwiftData model for them.
    }

    private func persistSleep(_ data: FitSleepData, device: Device) {
        if let session = data.session {
            var deepDuration = 0.0
            var lightDuration = 0.0
            var remDuration = 0.0
            var awakeDuration = 0.0
            for event in session.events {
                let duration = event.endDate.timeIntervalSince(event.startDate)
                switch event.stage {
                case .deep: deepDuration += duration
                case .light: lightDuration += duration
                case .rem: remDuration += duration
                case .awake: awakeDuration += duration
                }
            }
            modelContext.insert(SleepSession(
                startDate: session.inBedStartDate,
                endDate: session.inBedEndDate,
                deepDuration: deepDuration,
                lightDuration: lightDuration,
                remDuration: remDuration,
                awakeDuration: awakeDuration,
                overallScore: data.assessments.last?.overallScore.map { Int($0) },
                device: device
            ))
        }
        for assessment in data.assessments {
            guard let date = assessment.date else { continue }
            modelContext.insert(SleepAssessmentEntry(
                date: date,
                overallScore: assessment.overallScore.map { Int($0) },
                deepScore: assessment.deepScore.map { Int($0) },
                lightScore: assessment.lightScore.map { Int($0) },
                remScore: assessment.remScore.map { Int($0) },
                awakeScore: assessment.awakeScore.map { Int($0) },
                durationScore: assessment.durationScore.map { Int($0) },
                qualityScore: assessment.qualityScore.map { Int($0) },
                recoveryScore: assessment.recoveryScore.map { Int($0) },
                device: device
            ))
        }
        for nap in data.naps {
            guard let startDate = nap.startDate else { continue }
            modelContext.insert(NapEntry(startDate: startDate, endDate: nap.endDate, device: device))
        }
        for disruption in data.disruptions {
            guard let date = disruption.date else { continue }
            modelContext.insert(SleepDisruptionEntry(
                date: date,
                severity: disruption.severity.map { Int($0.rawValue) },
                overnight: disruption.overnight,
                device: device
            ))
        }
    }

    private func persistHrv(_ data: FitHrvData, device: Device) {
        for summary in data.summaries {
            guard let date = summary.date else { continue }
            modelContext.insert(HrvSummaryEntry(
                date: date,
                weeklyAverage: summary.weeklyAverage,
                lastNightAverage: summary.lastNightAverage,
                baselineLowUpper: summary.baselineLowUpper,
                baselineBalancedLower: summary.baselineBalancedLower,
                baselineBalancedUpper: summary.baselineBalancedUpper,
                device: device
            ))
        }
        for sample in data.hrvSamples {
            guard let timestamp = sample.timestamp, let value = sample.value else { continue }
            modelContext.insert(HrvSample(timestamp: timestamp, value: value, device: device))
        }
    }

    private func persistVitals(_ data: FitVitalsData, device: Device) {
        for weight in data.weights {
            guard let date = weight.date else { continue }
            modelContext.insert(WeightEntry(
                date: date,
                weight: weight.weight,
                percentFat: weight.percentFat,
                bmi: weight.bmi,
                muscleMass: weight.muscleMass,
                boneMass: weight.boneMass,
                device: device
            ))
        }
        for bloodPressure in data.bloodPressures {
            guard let date = bloodPressure.date else { continue }
            modelContext.insert(BloodPressureEntry(
                date: date,
                systolic: bloodPressure.systolic.map { Int($0) },
                diastolic: bloodPressure.diastolic.map { Int($0) },
                meanArterialPressure: bloodPressure.meanArterialPressure.map { Int($0) },
                heartRate: bloodPressure.heartRate.map { Int($0) },
                device: device
            ))
        }
    }

    /// Records that a sync session reached the device, updating its
    /// last-sync date.
    func recordSync(deviceId: String, deviceName: String) {
        guard let device = findOrCreateDevice(deviceId: deviceId, deviceName: deviceName) else { return }
        device.lastSyncDate = Date()
        try? modelContext.save()
    }

    /// Persists the watch battery level for the device.
    func recordBatteryLevel(_ percent: Int, deviceId: String, deviceName: String) {
        guard let device = findOrCreateDevice(deviceId: deviceId, deviceName: deviceName) else { return }
        device.batteryLevel = percent
        try? modelContext.save()
    }

    /// Reads the persisted dashboard stats (battery level and last-sync
    /// date) for a device, or nil values when the device is unknown.
    func persistedStats(deviceId: String) -> (batteryLevel: Int?, lastSyncDate: Date?) {
        let descriptor = FetchDescriptor<Device>()
        guard let device = try? modelContext.fetch(descriptor).first(where: { $0.deviceId == deviceId }) else {
            return (nil, nil)
        }
        return (device.batteryLevel, device.lastSyncDate)
    }

    private func findOrCreateDevice(deviceId: String, deviceName: String) -> Device? {
        let descriptor = FetchDescriptor<Device>()
        guard let device = try? modelContext.fetch(descriptor).first(where: { $0.deviceId == deviceId }) else {
            let newDevice = Device(deviceId: deviceId, name: deviceName)
            modelContext.insert(newDevice)
            return newDevice
        }
        return device
    }
}
#endif
