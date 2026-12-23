import Domain
import Foundation

#if canImport(SwiftData)
import GarminCore
import Persistence
import SwiftData

/// Persistence owner for all SwiftData access.
///
/// A dedicated actor (not a `Mutex<ModelContext>`): `ModelContext` is not
/// `Sendable` and must stay confined to one serial context — a mutex around
/// it would force an undocumented `@unchecked Sendable` escape hatch. Every
/// persist/fetch API is `async` and hops to this actor; only `Sendable`
/// domain entities cross the boundary, and `PersistentModel` objects never
/// leave it.
///
/// The `ModelContainer`/`ModelContext` are created lazily on first use, so
/// the store is opened on the actor's executor instead of the thread that
/// constructed the service (the app constructs it on the Main actor).
public actor SyncPersistenceService: GarminSyncPersistenceRepository {
    private let configuration: ModelConfiguration
    private var modelContainer: ModelContainer?
    private var contextStorage: ModelContext?
    private let healthKitRepository: (any HealthKitRepository)?

    public init(
        configuration: ModelConfiguration = ModelConfiguration(),
        healthKitRepository: (any HealthKitRepository)? = nil
    ) {
        self.configuration = configuration
        self.healthKitRepository = healthKitRepository
    }

    /// The sole SwiftData context, created lazily on this actor on first
    /// use. Confined to this actor: `PersistentModel` objects never leave it.
    public var modelContext: ModelContext {
        if let contextStorage { return contextStorage }
        do {
            let container = try ModelContainer(
                for: Device.self, ActivitySample.self, Workout.self, SleepSession.self, SleepStageEvent.self,
                PaiScore.self,
                ActivityRecord.self, WorkoutLap.self, StressSample.self, BodyBatterySample.self,
                Spo2Sample.self, RespirationRateSample.self, HrvSample.self, RestingHeartRateEntry.self,
                RestingMetabolicRateEntry.self, SleepAssessmentEntry.self, NapEntry.self,
                SleepDisruptionEntry.self, HrvSummaryEntry.self, WeightEntry.self, BloodPressureEntry.self,
                migrationPlan: PersistenceMigrationPlan.self,
                configurations: configuration
            )
            let context = ModelContext(container)
            modelContainer = container
            contextStorage = context
            return context
        } catch {
            fatalError("Failed to create ModelContainer: \(error)")
        }
    }

    /// Internal test hook: runs `body` against the confined context on this
    /// actor. The context never leaves the actor — the closure executes on
    /// the actor's executor and only `Sendable` values cross back out, so
    /// no `PersistentModel` object can escape. Tests use it to assert on
    /// persisted rows without leaving the confinement boundary.
    public func withModelContext<T: Sendable>(_ body: (ModelContext) throws -> T) async rethrows -> T {
        try body(modelContext)
    }

    /// Persists the parsed content of a downloaded FIT file. Throws when the
    /// model context save fails, so the sync service can emit the transient
    /// persist-failure alert and leave the item unsynced (FLAG-9).
    public func persist(_ result: FitParseResult, deviceId: String, deviceName: String) async throws {
        guard let device = findOrCreateDevice(deviceId: deviceId, deviceName: deviceName) else { return }
        try persist(result, device: device)
    }

    /// Persists the parsed content of an imported FIT file with no device
    /// link. Reachable only through the explicit "No device" choice in the
    /// import device picker; the rows join the standalone dedup domain
    /// (rows whose device is nil).
    public func persistStandalone(_ result: FitParseResult) async throws {
        try persist(result, device: nil)
    }

    /// Every device row stored in SwiftData, as Sendable DTOs sorted by
    /// name, for the import device picker. No `PersistentModel` object
    /// leaves the actor.
    public func knownDevices() async -> [DeviceInfo] {
        guard let devices = try? modelContext.fetch(FetchDescriptor<Device>()) else { return [] }
        return devices.map { DeviceInfo(deviceId: $0.deviceId, name: $0.name) }
            .sorted { $0.name < $1.name }
    }

    /// The single atomic persist path shared by the device-bound and the
    /// standalone imports: one `modelContext.save()` per import, so a failed
    /// save leaves no partial rows.
    private func persist(_ result: FitParseResult, device: Device?) throws {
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
        try modelContext.save()
    }

    private func persistActivity(_ data: FitActivityData, device: Device?) {
        var workoutByStartDate: [Date: Workout] = [:]
        for workout in fetchForDevice(Workout.self, device: device, deviceKeyPath: \.device) {
            workoutByStartDate[workout.startDate] = workout
        }
        var lapKeys = existingKeys(WorkoutLap.self, device: device, deviceKeyPath: \.device, key: \.startTime)
        var recordKeys = existingKeys(ActivityRecord.self, device: device, deviceKeyPath: \.device, key: \.timestamp)
        var sessions: [FitWorkoutSession] = []
        var workouts: [Workout] = []
        for session in data.sessions {
            guard let startDate = session.startTime ?? session.endTime else { continue }
            if let existing = workoutByStartDate[startDate] {
                // Already persisted: reuse the stored workout so that laps and
                // records still link to the matching session.
                sessions.append(session)
                workouts.append(existing)
                continue
            }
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
            workoutByStartDate[startDate] = workout
            sessions.append(session)
            workouts.append(workout)
        }
        for lap in data.laps {
            if let startTime = lap.startTime, lapKeys.contains(startTime) { continue }
            modelContext.insert(WorkoutLap(
                startTime: lap.startTime,
                duration: lap.duration,
                distance: lap.distance,
                averageHeartRate: lap.averageHeartRate.map { Int($0) },
                maxHeartRate: lap.maxHeartRate.map { Int($0) },
                workout: Self.matchingWorkout(date: lap.startTime, sessions: sessions, workouts: workouts),
                device: device
            ))
            if let startTime = lap.startTime { lapKeys.insert(startTime) }
        }
        for record in data.records {
            guard let timestamp = record.timestamp else { continue }
            if recordKeys.contains(timestamp) { continue }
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
            recordKeys.insert(timestamp)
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

    private func persistMonitoring(_ data: FitMonitoringData, device: Device?) {
        var sampleKeys = existingKeys(ActivitySample.self, device: device, deviceKeyPath: \.device, key: \.timestamp)
        for sample in data.samples {
            guard let date = sample.date else { continue }
            if sampleKeys.contains(date) { continue }
            modelContext.insert(ActivitySample(
                timestamp: date,
                heartRate: sample.heartRate.map { Int($0) },
                calories: sample.calories.map { Double($0) },
                activeCalories: sample.activeCalories.map { Int($0) },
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
            sampleKeys.insert(date)
        }
        var restingHeartRateKeys = existingKeys(
            RestingHeartRateEntry.self, device: device, deviceKeyPath: \.device, key: \.date
        )
        for sample in data.restingHeartRates {
            guard let date = sample.date else { continue }
            if restingHeartRateKeys.contains(date) { continue }
            modelContext.insert(RestingHeartRateEntry(
                date: date,
                restingHeartRate: sample.restingHeartRate.map { Int($0) },
                currentDayRestingHeartRate: sample.currentDayRestingHeartRate.map { Int($0) },
                device: device
            ))
            restingHeartRateKeys.insert(date)
        }
        var restingMetabolicRateKeys = existingKeys(
            RestingMetabolicRateEntry.self, device: device, deviceKeyPath: \.device, key: \.date
        )
        for sample in data.restingMetabolicRates {
            guard let date = sample.date else { continue }
            if restingMetabolicRateKeys.contains(date) { continue }
            modelContext.insert(RestingMetabolicRateEntry(
                date: date,
                restingMetabolicRate: sample.restingMetabolicRate.map { Int($0) },
                device: device
            ))
            restingMetabolicRateKeys.insert(date)
        }
        var stressKeys = existingKeys(StressSample.self, device: device, deviceKeyPath: \.device, key: \.timestamp)
        for sample in data.stresses {
            guard let timestamp = sample.timestamp else { continue }
            if stressKeys.contains(timestamp) { continue }
            modelContext.insert(StressSample(
                timestamp: timestamp,
                value: sample.value.map { Int($0) },
                device: device
            ))
            stressKeys.insert(timestamp)
        }
        var bodyBatteryKeys = existingKeys(
            BodyBatterySample.self, device: device, deviceKeyPath: \.device, key: \.timestamp
        )
        for sample in data.bodyBatterySamples {
            guard let timestamp = sample.timestamp else { continue }
            if bodyBatteryKeys.contains(timestamp) { continue }
            modelContext.insert(BodyBatterySample(timestamp: timestamp, level: sample.level, device: device))
            bodyBatteryKeys.insert(timestamp)
        }
        var spo2Keys = existingKeys(Spo2Sample.self, device: device, deviceKeyPath: \.device, key: \.timestamp)
        for sample in data.spo2Samples {
            guard let timestamp = sample.timestamp else { continue }
            if spo2Keys.contains(timestamp) { continue }
            modelContext.insert(Spo2Sample(
                timestamp: timestamp,
                reading: sample.reading.map { Int($0) },
                confidence: sample.confidence.map { Int($0) },
                mode: sample.mode.map { String(describing: $0) },
                device: device
            ))
            spo2Keys.insert(timestamp)
        }
        var respirationRateKeys = existingKeys(
            RespirationRateSample.self, device: device, deviceKeyPath: \.device, key: \.timestamp
        )
        for sample in data.respirationRateSamples {
            guard let timestamp = sample.timestamp else { continue }
            if respirationRateKeys.contains(timestamp) { continue }
            modelContext.insert(RespirationRateSample(timestamp: timestamp, rate: sample.rate, device: device))
            respirationRateKeys.insert(timestamp)
        }
        var hrvKeys = existingKeys(HrvSample.self, device: device, deviceKeyPath: \.device, key: \.timestamp)
        for sample in data.hrvSamples {
            guard let timestamp = sample.timestamp, let value = sample.value else { continue }
            if hrvKeys.contains(timestamp) { continue }
            modelContext.insert(HrvSample(timestamp: timestamp, value: value, device: device))
            hrvKeys.insert(timestamp)
        }
        // Battery samples are parsed but not persisted: the plan defines no
        // SwiftData model for them.
    }

    private func persistSleep(_ data: FitSleepData, device: Device?) {
        var sessionKeys = existingKeys(SleepSession.self, device: device, deviceKeyPath: \.device, key: \.startDate)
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
            if !sessionKeys.contains(session.inBedStartDate) {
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
                sessionKeys.insert(session.inBedStartDate)
            }
            // Persist each FIT stage event for the DAY hypnogram, keeping the
            // SleepSession duration aggregation above unchanged.
            var stageEventKeys = existingKeys(
                SleepStageEvent.self, device: device, deviceKeyPath: \.device, key: \.startDate
            )
            for event in session.events {
                if stageEventKeys.contains(event.startDate) { continue }
                modelContext.insert(SleepStageEvent(
                    startDate: event.startDate,
                    endDate: event.endDate,
                    stage: event.stage.rawValue,
                    device: device
                ))
                stageEventKeys.insert(event.startDate)
            }
        }
        var assessmentKeys = existingKeys(
            SleepAssessmentEntry.self, device: device, deviceKeyPath: \.device, key: \.date
        )
        for assessment in data.assessments {
            guard let date = assessment.date else { continue }
            if assessmentKeys.contains(date) { continue }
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
            assessmentKeys.insert(date)
        }
        var napKeys = existingKeys(NapEntry.self, device: device, deviceKeyPath: \.device, key: \.startDate)
        for nap in data.naps {
            guard let startDate = nap.startDate else { continue }
            if napKeys.contains(startDate) { continue }
            modelContext.insert(NapEntry(startDate: startDate, endDate: nap.endDate, device: device))
            napKeys.insert(startDate)
        }
        var disruptionKeys = existingKeys(
            SleepDisruptionEntry.self, device: device, deviceKeyPath: \.device, key: \.date
        )
        for disruption in data.disruptions {
            guard let date = disruption.date else { continue }
            if disruptionKeys.contains(date) { continue }
            modelContext.insert(SleepDisruptionEntry(
                date: date,
                severity: disruption.severity.map { Int($0.rawValue) },
                overnight: disruption.overnight,
                device: device
            ))
            disruptionKeys.insert(date)
        }
    }

    private func persistHrv(_ data: FitHrvData, device: Device?) {
        var summaryKeys = existingKeys(HrvSummaryEntry.self, device: device, deviceKeyPath: \.device, key: \.date)
        for summary in data.summaries {
            guard let date = summary.date else { continue }
            if summaryKeys.contains(date) { continue }
            modelContext.insert(HrvSummaryEntry(
                date: date,
                weeklyAverage: summary.weeklyAverage,
                lastNightAverage: summary.lastNightAverage,
                baselineLowUpper: summary.baselineLowUpper,
                baselineBalancedLower: summary.baselineBalancedLower,
                baselineBalancedUpper: summary.baselineBalancedUpper,
                device: device
            ))
            summaryKeys.insert(date)
        }
        var sampleKeys = existingKeys(HrvSample.self, device: device, deviceKeyPath: \.device, key: \.timestamp)
        for sample in data.hrvSamples {
            guard let timestamp = sample.timestamp, let value = sample.value else { continue }
            if sampleKeys.contains(timestamp) { continue }
            modelContext.insert(HrvSample(timestamp: timestamp, value: value, device: device))
            sampleKeys.insert(timestamp)
        }
    }

    private func persistVitals(_ data: FitVitalsData, device: Device?) {
        var weightKeys = existingKeys(WeightEntry.self, device: device, deviceKeyPath: \.device, key: \.date)
        for weight in data.weights {
            guard let date = weight.date else { continue }
            if weightKeys.contains(date) { continue }
            modelContext.insert(WeightEntry(
                date: date,
                weight: weight.weight,
                percentFat: weight.percentFat,
                bmi: weight.bmi,
                muscleMass: weight.muscleMass,
                boneMass: weight.boneMass,
                device: device
            ))
            weightKeys.insert(date)
        }
        var bloodPressureKeys = existingKeys(
            BloodPressureEntry.self, device: device, deviceKeyPath: \.device, key: \.date
        )
        for bloodPressure in data.bloodPressures {
            guard let date = bloodPressure.date else { continue }
            if bloodPressureKeys.contains(date) { continue }
            modelContext.insert(BloodPressureEntry(
                date: date,
                systolic: bloodPressure.systolic.map { Int($0) },
                diastolic: bloodPressure.diastolic.map { Int($0) },
                meanArterialPressure: bloodPressure.meanArterialPressure.map { Int($0) },
                heartRate: bloodPressure.heartRate.map { Int($0) },
                device: device
            ))
            bloodPressureKeys.insert(date)
        }
    }

    /// Fetches the rows already stored for `device` in the given model type.
    /// With `device == nil` it fetches the standalone rows (whose device
    /// relationship is nil), the dedup domain of the explicit "No device"
    /// import choice.
    private func fetchForDevice<M: PersistentModel>(
        _ type: M.Type,
        device: Device?,
        deviceKeyPath: KeyPath<M, Device?>
    ) -> [M] {
        guard let items = try? modelContext.fetch(FetchDescriptor<M>()) else { return [] }
        return items.filter { item in
            let rowDevice = item[keyPath: deviceKeyPath]
            if let device {
                return rowDevice?.persistentModelID == device.persistentModelID
            }
            return rowDevice == nil
        }
    }

    /// Fetches the dedup keys (dates) already stored for `device` in the given
    /// model type, so that re-downloaded files skip rows that already exist.
    private func existingKeys<M: PersistentModel, K: Hashable>(
        _ type: M.Type,
        device: Device?,
        deviceKeyPath: KeyPath<M, Device?>,
        key: (M) -> K?
    ) -> Set<K> {
        var keys: Set<K> = []
        for item in fetchForDevice(type, device: device, deviceKeyPath: deviceKeyPath) {
            if let value = key(item) {
                keys.insert(value)
            }
        }
        return keys
    }

    /// Records that a sync session reached the device, updating its
    /// last-sync date.
    public func recordSync(deviceId: String, deviceName: String) async {
        guard let device = findOrCreateDevice(deviceId: deviceId, deviceName: deviceName) else { return }
        device.lastSyncDate = Date()
        try? modelContext.save()
    }

    /// Persists the watch battery level for the device.
    public func recordBatteryLevel(_ percent: Int, deviceId: String, deviceName: String) async {
        guard let device = findOrCreateDevice(deviceId: deviceId, deviceName: deviceName) else { return }
        device.batteryLevel = percent
        try? modelContext.save()
    }

    /// Reads the persisted dashboard stats (battery level and last-sync
    /// date) for a device, or nil values when the device is unknown.
    public func persistedStats(deviceId: String) async -> (batteryLevel: Int?, lastSyncDate: Date?) {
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
