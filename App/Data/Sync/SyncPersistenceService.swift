import Domain
import Foundation
import GarminCore
import Persistence
import SQLiteData

/// Persistence owner for all SQLiteData access.
///
/// A dedicated actor (not a mutex around the database): the `DatabaseQueue`
/// is not `Sendable` and must stay confined to one serial context. Every
/// persist/fetch API is `async` and hops to this actor; only `Sendable`
/// domain entities cross the boundary, and `@Table` row values never leave
/// it.
///
/// The `DatabaseQueue` is created lazily on first use, so the store is
/// opened on the actor's executor instead of the thread that constructed the
/// service (the app constructs it on the Main actor).
public actor SyncPersistenceService: GarminSyncPersistenceRepository {
    private var databaseStorage: DatabaseQueue?
    private let healthKitRepository: (any HealthKitRepository)?
    /// Called after every successful database write so the app can reload
    /// the home-screen widget whenever new data is saved, regardless of the
    /// save path (BLE sync, FIT import, debug seed) (A8, R3.4). Set at
    /// construction; nil in tests.
    private let onDataSaved: (@Sendable () -> Void)?

    /// `database` injects a pre-configured queue (tests pass an in-memory
    /// one from `PersistenceDatabase.makeQueue()`); when nil, the store is
    /// created lazily in the shared App Group container (D1).
    public init(
        database: DatabaseQueue? = nil,
        healthKitRepository: (any HealthKitRepository)? = nil,
        onDataSaved: (@Sendable () -> Void)? = nil
    ) {
        databaseStorage = database
        self.healthKitRepository = healthKitRepository
        self.onDataSaved = onDataSaved
    }

    /// The sole database queue, created lazily on this actor on first use.
    /// Confined to this actor: `@Table` row values never leave it.
    internal var database: DatabaseQueue {
        if let storage = databaseStorage { return storage }
        do {
            let queue = try PersistenceDatabase.makeQueue(path: Self.defaultDatabasePath)
            databaseStorage = queue
            return queue
        } catch {
            fatalError("Failed to create persistence database: \(error)")
        }
    }

    /// Synchronous wrappers around the queue's `read`/`write`. GRDB also
    /// offers async `@Sendable` overloads, which async contexts prefer; these
    /// helpers keep every queue access on the synchronous variants so closures
    /// may capture non-`Sendable` values (e.g. `FitParseResult`).
    internal func read<T>(_ body: (Database) throws -> T) throws -> T {
        try database.read(body)
    }

    internal func write<T>(_ body: (Database) throws -> T) throws -> T {
        let result = try database.write(body)
        onDataSaved?()
        return result
    }

    /// The on-disk store location: the App Group container shared with the
    /// widget extension (D1, A4), local-only. Internal so tests can assert
    /// the app and the widget resolve the same URL (R3.1).
    static var defaultDatabasePath: String {
        guard
            let container = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: "group.com.garminsync.shared"
            ) else
        {
            fatalError("App Group container not found")
        }
        return container.appendingPathComponent("persistence.sqlite").path
    }

    /// Internal test hook: runs `body` against the confined database on this
    /// actor inside a write transaction. The database never leaves the
    /// actor — the closure executes on the actor's executor and only
    /// `Sendable` values cross back out, so no `@Table` row can escape.
    /// Tests use it to assert on persisted rows without leaving the
    /// confinement boundary.
    public func withDatabase<T: Sendable>(_ body: (Database) throws -> T) async throws -> T {
        try write(body)
    }

    /// Persists the parsed content of a downloaded FIT file. Throws when the
    /// persist section fails, so the sync service can emit the transient
    /// persist-failure alert and leave the item unsynced (FLAG-9).
    public func persist(_ result: FitParseResult, deviceId: String, deviceName: String) async throws {
        try write { db in
            let device = try Self.findOrCreateDevice(in: db, deviceId: deviceId, deviceName: deviceName)
            try Self.persist(result, in: db, deviceID: device.id)
        }
    }

    /// Persists the parsed content of an imported FIT file with no device
    /// link. Reachable only through the explicit "No device" choice in the
    /// import device picker; the rows join the standalone dedup domain
    /// (rows whose device foreign key is nil).
    public func persistStandalone(_ result: FitParseResult) async throws {
        try write { db in
            try Self.persist(result, in: db, deviceID: nil)
        }
    }

    /// Every device row stored in the SQLite store, as Sendable DTOs sorted
    /// by name, for the import device picker. No `@Table` row leaves the
    /// actor.
    public func knownDevices() async -> [DeviceInfo] {
        let devices: [Device] = (try? read { db in try Device.all.fetchAll(db) }) ?? []
        return devices.map { DeviceInfo(deviceId: $0.deviceId, name: $0.name) }
            .sorted { $0.name < $1.name }
    }

    /// The single atomic persist path shared by the device-bound and the
    /// standalone imports: one `database.write` transaction per import, so a
    /// failed save leaves no partial rows.
    private static func persist(_ result: FitParseResult, in db: Database, deviceID: Device.ID?) throws {
        switch result {
        case .activity(let data):
            try persistActivity(data, in: db, deviceID: deviceID)
        case .monitoring(let data):
            try persistMonitoring(data, in: db, deviceID: deviceID)
        case .sleep(let data):
            try persistSleep(data, in: db, deviceID: deviceID)
        case .hrv(let data):
            try persistHrv(data, in: db, deviceID: deviceID)
        case .vitals(let data):
            try persistVitals(data, in: db, deviceID: deviceID)
        case .goals(let data):
            try persistGoals(data, in: db, deviceID: deviceID)
        case .settings(let data):
            try persistSettings(data, in: db, deviceID: deviceID)
        }
    }

    private static func persistActivity(_ data: FitActivityData, in db: Database, deviceID: Device.ID?) throws {
        var workoutIDByStartDate: [Date: Workout.ID] = [:]
        for workout in fetchForDevice(Workout.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, in: db) {
            workoutIDByStartDate[workout.startDate] = workout.id
        }
        var lapKeys = existingKeys(
            WorkoutLap.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, key: \.startTime, in: db
        )
        var recordKeys = existingKeys(
            ActivityRecord.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, key: \.timestamp, in: db
        )
        var sessions: [FitWorkoutSession] = []
        var workoutIDs: [Workout.ID] = []
        for session in data.sessions {
            guard let startDate = session.startTime ?? session.endTime else { continue }
            if let existingID = workoutIDByStartDate[startDate] {
                // Already persisted: reuse the stored workout id so that laps
                // and records still link to the matching session.
                sessions.append(session)
                workoutIDs.append(existingID)
                continue
            }
            let workout = Workout(
                title: session.sportName ?? "Workout",
                startDate: startDate,
                sport: session.sportName,
                subSport: session.subSport.map { String(describing: $0) },
                endDate: session.endTime,
                distance: session.totalDistance,
                duration: session.totalElapsedTime,
                averageHeartRate: session.averageHeartRate.map { Int($0) },
                maxHeartRate: session.maxHeartRate.map { Int($0) },
                calories: session.totalCalories.map { Int($0) },
                averageSpeed: session.averageSpeed,
                maxSpeed: session.maxSpeed,
                averagePower: session.averagePower.map { Int($0) },
                maxPower: session.maxPower.map { Int($0) },
                normalizedPower: session.normalizedPower.map { Int($0) },
                averageCadence: session.averageCadence.map { Int($0) },
                totalAscent: session.totalAscent.map { Int($0) },
                totalDescent: session.totalDescent.map { Int($0) },
                totalTrainingEffect: session.totalTrainingEffect,
                trainingStressScore: session.trainingStressScore,
                intensityFactor: session.intensityFactor,
                deviceID: deviceID
            )
            try Workout.insert { workout }.execute(db)
            workoutIDByStartDate[startDate] = workout.id
            sessions.append(session)
            workoutIDs.append(workout.id)
        }
        for lap in data.laps {
            if let startTime = lap.startTime, lapKeys.contains(startTime) { continue }
            try WorkoutLap.insert {
                WorkoutLap(
                    startTime: lap.startTime,
                    duration: lap.duration,
                    distance: lap.distance,
                    averageHeartRate: lap.averageHeartRate.map { Int($0) },
                    maxHeartRate: lap.maxHeartRate.map { Int($0) },
                    workoutID: Self.matchingWorkoutID(
                        date: lap.startTime, sessions: sessions, workoutIDs: workoutIDs
                    ),
                    deviceID: deviceID
                )
            }
            .execute(db)
            if let startTime = lap.startTime { lapKeys.insert(startTime) }
        }
        for record in data.records {
            guard let timestamp = record.timestamp else { continue }
            if recordKeys.contains(timestamp) { continue }
            try ActivityRecord.insert {
                ActivityRecord(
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
                    workoutID: Self.matchingWorkoutID(
                        date: timestamp, sessions: sessions, workoutIDs: workoutIDs
                    ),
                    deviceID: deviceID
                )
            }
            .execute(db)
            recordKeys.insert(timestamp)
        }
        var timeInZoneKeys = existingKeys(
            WorkoutTimeInZone.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, key: { $0.timestamp }, in: db
        )
        for timeInZone in data.timeInZones {
            guard let timestamp = timeInZone.timestamp, !timeInZoneKeys.contains(timestamp) else { continue }
            let zones = Array(timeInZone.timeInHrZone.prefix(5))
            try WorkoutTimeInZone.insert {
                WorkoutTimeInZone(
                    timestamp: timestamp,
                    zone1: zones.indices.contains(0) ? zones[0] : nil,
                    zone2: zones.indices.contains(1) ? zones[1] : nil,
                    zone3: zones.indices.contains(2) ? zones[2] : nil,
                    zone4: zones.indices.contains(3) ? zones[3] : nil,
                    zone5: zones.indices.contains(4) ? zones[4] : nil,
                    workoutID: Self.matchingWorkoutID(
                        date: timestamp, sessions: sessions, workoutIDs: workoutIDs
                    ),
                    deviceID: deviceID
                )
            }
            .execute(db)
            timeInZoneKeys.insert(timestamp)
        }
        // The watch's HR zone configuration: state, not history — the
        // device's row is replaced wholesale so the latest zone setup wins.
        if let config = data.hrZoneConfig {
            try deleteDomainRows(
                HrZoneConfigEntry.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, in: db
            )
            let boundaries = Array(config.zoneHighBpm.prefix(5))
            try HrZoneConfigEntry.insert {
                HrZoneConfigEntry(
                    maxHeartRate: config.maxHeartRate.map { Int($0) },
                    thresholdHeartRate: config.thresholdHeartRate.map { Int($0) },
                    boundary1: boundaries.indices.contains(0) ? Int(boundaries[0]) : nil,
                    boundary2: boundaries.indices.contains(1) ? Int(boundaries[1]) : nil,
                    boundary3: boundaries.indices.contains(2) ? Int(boundaries[2]) : nil,
                    boundary4: boundaries.indices.contains(3) ? Int(boundaries[3]) : nil,
                    boundary5: boundaries.indices.contains(4) ? Int(boundaries[4]) : nil,
                    deviceID: deviceID
                )
            }
            .execute(db)
        }
    }

    /// Links a lap or record to the workout of the session whose time range
    /// contains it, falling back to the only workout when there is just one.
    private static func matchingWorkoutID(
        date: Date?,
        sessions: [FitWorkoutSession],
        workoutIDs: [Workout.ID]
    ) -> Workout.ID? {
        if let date {
            for (index, session) in sessions.enumerated() {
                if let start = session.startTime, date < start { continue }
                if let end = session.endTime, date > end { continue }
                return workoutIDs[index]
            }
        }
        return workoutIDs.count == 1 ? workoutIDs.first : nil
    }

    private static func persistMonitoring(_ data: FitMonitoringData, in db: Database, deviceID: Device.ID?) throws {
        var sampleKeys = existingKeys(
            ActivitySample.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, key: \.timestamp, in: db
        )
        for sample in data.samples {
            guard let date = sample.date else { continue }
            if sampleKeys.contains(date) { continue }
            try ActivitySample.insert {
                ActivitySample(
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
                    deviceID: deviceID
                )
            }
            .execute(db)
            sampleKeys.insert(date)
        }
        var restingHeartRateKeys = existingKeys(
            RestingHeartRateEntry.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, key: \.date, in: db
        )
        for sample in data.restingHeartRates {
            guard let date = sample.date else { continue }
            if restingHeartRateKeys.contains(date) { continue }
            try RestingHeartRateEntry.insert {
                RestingHeartRateEntry(
                    date: date,
                    restingHeartRate: sample.restingHeartRate.map { Int($0) },
                    currentDayRestingHeartRate: sample.currentDayRestingHeartRate.map { Int($0) },
                    deviceID: deviceID
                )
            }
            .execute(db)
            restingHeartRateKeys.insert(date)
        }
        var restingMetabolicRateKeys = existingKeys(
            RestingMetabolicRateEntry.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, key: \.date, in: db
        )
        for sample in data.restingMetabolicRates {
            guard let date = sample.date else { continue }
            if restingMetabolicRateKeys.contains(date) { continue }
            try RestingMetabolicRateEntry.insert {
                RestingMetabolicRateEntry(
                    date: date,
                    restingMetabolicRate: sample.restingMetabolicRate.map { Int($0) },
                    deviceID: deviceID
                )
            }
            .execute(db)
            restingMetabolicRateKeys.insert(date)
        }
        var stressKeys = existingKeys(
            StressSample.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, key: \.timestamp, in: db
        )
        for sample in data.stresses {
            guard let timestamp = sample.timestamp else { continue }
            if stressKeys.contains(timestamp) { continue }
            try StressSample.insert {
                StressSample(timestamp: timestamp, value: sample.value.map { Int($0) }, deviceID: deviceID)
            }
            .execute(db)
            stressKeys.insert(timestamp)
        }
        var bodyBatteryKeys = existingKeys(
            BodyBatterySample.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, key: \.timestamp, in: db
        )
        for sample in data.bodyBatterySamples {
            guard let timestamp = sample.timestamp else { continue }
            if bodyBatteryKeys.contains(timestamp) { continue }
            try BodyBatterySample.insert {
                BodyBatterySample(timestamp: timestamp, level: sample.level, deviceID: deviceID)
            }
            .execute(db)
            bodyBatteryKeys.insert(timestamp)
        }
        var spo2Keys = existingKeys(
            Spo2Sample.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, key: \.timestamp, in: db
        )
        for sample in data.spo2Samples {
            guard let timestamp = sample.timestamp else { continue }
            if spo2Keys.contains(timestamp) { continue }
            try Spo2Sample.insert {
                Spo2Sample(
                    timestamp: timestamp,
                    reading: sample.reading.map { Int($0) },
                    confidence: sample.confidence.map { Int($0) },
                    mode: sample.mode.map { String(describing: $0) },
                    deviceID: deviceID
                )
            }
            .execute(db)
            spo2Keys.insert(timestamp)
        }
        var respirationRateKeys = existingKeys(
            RespirationRateSample.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, key: \.timestamp, in: db
        )
        for sample in data.respirationRateSamples {
            guard let timestamp = sample.timestamp else { continue }
            if respirationRateKeys.contains(timestamp) { continue }
            try RespirationRateSample.insert {
                RespirationRateSample(timestamp: timestamp, rate: sample.rate, deviceID: deviceID)
            }
            .execute(db)
            respirationRateKeys.insert(timestamp)
        }
        var hrvKeys = existingKeys(
            HrvSample.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, key: \.timestamp, in: db
        )
        for sample in data.hrvSamples {
            guard let timestamp = sample.timestamp, let value = sample.value else { continue }
            if hrvKeys.contains(timestamp) { continue }
            try HrvSample.insert { HrvSample(timestamp: timestamp, value: value, deviceID: deviceID) }.execute(db)
            hrvKeys.insert(timestamp)
        }
        var batteryKeys = existingKeys(
            BatterySampleEntry.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, key: \.timestamp, in: db
        )
        for sample in data.batterySamples {
            guard let timestamp = sample.timestamp else { continue }
            if batteryKeys.contains(timestamp) { continue }
            try BatterySampleEntry.insert {
                BatterySampleEntry(
                    timestamp: timestamp,
                    level: sample.capacity.map { Int($0) },
                    deviceID: deviceID
                )
            }
            .execute(db)
            batteryKeys.insert(timestamp)
        }
    }

    /// Persists the goals the watch synced: the user's current Garmin Connect
    /// goals. Goals are state, not history — the device's rows are replaced
    /// wholesale on every goals sync, so a changed goal value lands even
    /// when its start date is unchanged.
    private static func persistGoals(_ data: FitGoalsData, in db: Database, deviceID: Device.ID?) throws {
        try deleteDomainRows(
            GoalEntry.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, in: db
        )
        for sample in data.samples {
            guard let type = sample.type else { continue }
            try GoalEntry.insert {
                GoalEntry(
                    type: Int(type.rawValue),
                    value: sample.value.map { Double($0) },
                    targetValue: sample.targetValue.map { Double($0) },
                    recurrence: sample.recurrence.map { Int($0.rawValue) },
                    enabled: sample.enabled,
                    startDate: sample.startDate,
                    endDate: sample.endDate,
                    sport: sample.sport.map { String(describing: $0) },
                    deviceID: deviceID
                )
            }
            .execute(db)
        }
    }

    /// Persists the user profile from the watch's settings file. Like goals,
    /// the profile is current state: the device's row is replaced wholesale
    /// on every settings sync.
    private static func persistSettings(_ data: FitSettingsData, in db: Database, deviceID: Device.ID?) throws {
        guard let profile = data.profile else { return }
        try deleteDomainRows(
            UserProfileEntry.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, in: db
        )
        try UserProfileEntry.insert {
            UserProfileEntry(
                date: profile.date,
                gender: profile.gender.map { String(describing: $0) },
                age: profile.age.map { Int($0) },
                height: profile.height,
                weight: profile.weight,
                restingHeartRate: profile.restingHeartRate.map { Int($0) },
                maxHeartRate: profile.maxHeartRate.map { Int($0) },
                maxRunningHeartRate: profile.maxRunningHeartRate.map { Int($0) },
                maxBikingHeartRate: profile.maxBikingHeartRate.map { Int($0) },
                deviceID: deviceID
            )
        }
        .execute(db)
    }

    /// Deletes every row of `type` in the dedup domain of `deviceID` (the
    /// device's rows, or the standalone rows when nil).
    private static func deleteDomainRows<M: PrimaryKeyedTable>(
        _ type: M.Type,
        deviceID: Device.ID?,
        deviceIDKeyPath: KeyPath<M, Device.ID?>,
        in db: Database
    ) throws where M.QueryOutput == M {
        for row in fetchForDevice(type, deviceID: deviceID, deviceIDKeyPath: deviceIDKeyPath, in: db) {
            try type.delete(row).execute(db)
        }
    }

    private static func persistSleep(_ data: FitSleepData, in db: Database, deviceID: Device.ID?) throws {
        var sessionKeys = existingKeys(
            SleepSession.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, key: \.startDate, in: db
        )
        if let session = data.session {
            // Persist each FIT stage event for the DAY hypnogram first. The
            // session's duration aggregates are then recomputed from the
            // merged event set — rows already persisted plus this file's new
            // rows — so a re-sent or extended sleep file updates the hero
            // "asleep" number together with the hypnogram instead of
            // freezing it at the first import.
            var stageEventKeys = existingKeys(
                SleepStageEvent.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, key: \.startDate, in: db
            )
            var nightEvents: [(startDate: Date, endDate: Date, stage: String)] = fetchForDevice(
                SleepStageEvent.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, in: db
            )
            .filter {
                $0.startDate >= session.inBedStartDate && $0.startDate <= session.inBedEndDate
            }
            .map { (startDate: $0.startDate, endDate: $0.endDate, stage: $0.stage) }
            for event in session.events {
                if stageEventKeys.contains(event.startDate) { continue }
                try SleepStageEvent.insert {
                    SleepStageEvent(
                        startDate: event.startDate,
                        endDate: event.endDate,
                        stage: event.stage.rawValue,
                        deviceID: deviceID
                    )
                }
                .execute(db)
                stageEventKeys.insert(event.startDate)
                nightEvents.append(
                    (startDate: event.startDate, endDate: event.endDate, stage: event.stage.rawValue)
                )
            }

            var deepDuration = 0.0
            var lightDuration = 0.0
            var remDuration = 0.0
            var awakeDuration = 0.0
            for event in nightEvents {
                let duration = max(event.endDate.timeIntervalSince(event.startDate), 0)
                switch event.stage {
                case SleepStage.deep.rawValue: deepDuration += duration
                case SleepStage.light.rawValue: lightDuration += duration
                case SleepStage.rem.rawValue: remDuration += duration
                case SleepStage.awake.rawValue: awakeDuration += duration
                default: break
                }
            }
            let overallScore = data.assessments.last?.overallScore.map { Int($0) }
            if sessionKeys.contains(session.inBedStartDate) {
                if var existing = fetchForDevice(
                    SleepSession.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, in: db
                ).first(where: { $0.startDate == session.inBedStartDate }) {
                    existing.endDate = session.inBedEndDate
                    existing.deepDuration = deepDuration
                    existing.lightDuration = lightDuration
                    existing.remDuration = remDuration
                    existing.awakeDuration = awakeDuration
                    if let overallScore {
                        existing.overallScore = overallScore
                    }
                    try? SleepSession.update(existing).execute(db)
                }
            } else {
                try SleepSession.insert {
                    SleepSession(
                        startDate: session.inBedStartDate,
                        endDate: session.inBedEndDate,
                        deepDuration: deepDuration,
                        lightDuration: lightDuration,
                        remDuration: remDuration,
                        awakeDuration: awakeDuration,
                        overallScore: overallScore,
                        deviceID: deviceID
                    )
                }
                .execute(db)
                sessionKeys.insert(session.inBedStartDate)
            }
        }
        var assessmentKeys = existingKeys(
            SleepAssessmentEntry.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, key: \.date, in: db
        )
        for assessment in data.assessments {
            guard let date = assessment.date else { continue }
            if assessmentKeys.contains(date) { continue }
            try SleepAssessmentEntry.insert {
                SleepAssessmentEntry(
                    date: date,
                    overallScore: assessment.overallScore.map { Int($0) },
                    deepScore: assessment.deepScore.map { Int($0) },
                    lightScore: assessment.lightScore.map { Int($0) },
                    remScore: assessment.remScore.map { Int($0) },
                    awakeScore: assessment.awakeScore.map { Int($0) },
                    durationScore: assessment.durationScore.map { Int($0) },
                    qualityScore: assessment.qualityScore.map { Int($0) },
                    recoveryScore: assessment.recoveryScore.map { Int($0) },
                    deviceID: deviceID
                )
            }
            .execute(db)
            assessmentKeys.insert(date)
        }
        var napKeys = existingKeys(
            NapEntry.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, key: \.startDate, in: db
        )
        for nap in data.naps {
            guard let startDate = nap.startDate else { continue }
            if napKeys.contains(startDate) { continue }
            try NapEntry.insert { NapEntry(startDate: startDate, endDate: nap.endDate, deviceID: deviceID) }
                .execute(db)
            napKeys.insert(startDate)
        }
        var disruptionKeys = existingKeys(
            SleepDisruptionEntry.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, key: \.date, in: db
        )
        for disruption in data.disruptions {
            guard let date = disruption.date else { continue }
            if disruptionKeys.contains(date) { continue }
            try SleepDisruptionEntry.insert {
                SleepDisruptionEntry(
                    date: date,
                    severity: disruption.severity.map { Int($0.rawValue) },
                    overnight: disruption.overnight,
                    deviceID: deviceID
                )
            }
            .execute(db)
            disruptionKeys.insert(date)
        }
    }

    private static func persistHrv(_ data: FitHrvData, in db: Database, deviceID: Device.ID?) throws {
        var summaryKeys = existingKeys(
            HrvSummaryEntry.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, key: \.date, in: db
        )
        for summary in data.summaries {
            guard let date = summary.date else { continue }
            if summaryKeys.contains(date) { continue }
            try HrvSummaryEntry.insert {
                HrvSummaryEntry(
                    date: date,
                    weeklyAverage: summary.weeklyAverage,
                    lastNightAverage: summary.lastNightAverage,
                    baselineLowUpper: summary.baselineLowUpper,
                    baselineBalancedLower: summary.baselineBalancedLower,
                    baselineBalancedUpper: summary.baselineBalancedUpper,
                    deviceID: deviceID
                )
            }
            .execute(db)
            summaryKeys.insert(date)
        }
        var sampleKeys = existingKeys(
            HrvSample.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, key: \.timestamp, in: db
        )
        for sample in data.hrvSamples {
            guard let timestamp = sample.timestamp, let value = sample.value else { continue }
            if sampleKeys.contains(timestamp) { continue }
            try HrvSample.insert { HrvSample(timestamp: timestamp, value: value, deviceID: deviceID) }.execute(db)
            sampleKeys.insert(timestamp)
        }
    }

    private static func persistVitals(_ data: FitVitalsData, in db: Database, deviceID: Device.ID?) throws {
        var weightKeys = existingKeys(
            WeightEntry.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, key: \.date, in: db
        )
        for weight in data.weights {
            guard let date = weight.date else { continue }
            if weightKeys.contains(date) { continue }
            try WeightEntry.insert {
                WeightEntry(
                    date: date,
                    weight: weight.weight,
                    percentFat: weight.percentFat,
                    bmi: weight.bmi,
                    muscleMass: weight.muscleMass,
                    boneMass: weight.boneMass,
                    deviceID: deviceID
                )
            }
            .execute(db)
            weightKeys.insert(date)
        }
        var bloodPressureKeys = existingKeys(
            BloodPressureEntry.self, deviceID: deviceID, deviceIDKeyPath: \.deviceID, key: \.date, in: db
        )
        for bloodPressure in data.bloodPressures {
            guard let date = bloodPressure.date else { continue }
            if bloodPressureKeys.contains(date) { continue }
            try BloodPressureEntry.insert {
                BloodPressureEntry(
                    date: date,
                    systolic: bloodPressure.systolic.map { Int($0) },
                    diastolic: bloodPressure.diastolic.map { Int($0) },
                    meanArterialPressure: bloodPressure.meanArterialPressure.map { Int($0) },
                    heartRate: bloodPressure.heartRate.map { Int($0) },
                    deviceID: deviceID
                )
            }
            .execute(db)
            bloodPressureKeys.insert(date)
        }
    }

    /// Fetches the rows already stored for `deviceID` in the given table
    /// type. With `deviceID == nil` it fetches the standalone rows (whose
    /// device foreign key is nil), the dedup domain of the explicit "No
    /// device" import choice.
    private static func fetchForDevice<M: Table>(
        _ type: M.Type,
        deviceID: Device.ID?,
        deviceIDKeyPath: KeyPath<M, Device.ID?>,
        in db: Database
    ) -> [M] where M.QueryOutput == M {
        guard let items = try? type.all.fetchAll(db) else { return [] }
        return items.filter { $0[keyPath: deviceIDKeyPath] == deviceID }
    }

    /// Fetches the dedup keys (dates) already stored for `deviceID` in the
    /// given table type, so that re-downloaded files skip rows that already
    /// exist.
    private static func existingKeys<M: Table, K: Hashable>(
        _ type: M.Type,
        deviceID: Device.ID?,
        deviceIDKeyPath: KeyPath<M, Device.ID?>,
        key: (M) -> K?,
        in db: Database
    ) -> Set<K> where M.QueryOutput == M {
        var keys: Set<K> = []
        for item in fetchForDevice(type, deviceID: deviceID, deviceIDKeyPath: deviceIDKeyPath, in: db) {
            if let value = key(item) {
                keys.insert(value)
            }
        }
        return keys
    }

    /// Fetches every row of `type` linked to the device with the given
    /// `deviceId`, for the query extensions. With an unknown `deviceId` no
    /// row matches (child rows of a deleted device have a nil foreign key).
    internal func fetchRows<M: Table>(
        _ type: M.Type,
        deviceId: String,
        deviceIDKeyPath: KeyPath<M, Device.ID?>
    ) -> [M] where M.QueryOutput == M {
        (try? read { db in
            guard let rows = try? type.all.fetchAll(db) else { return [] }
            let deviceIDs = (try? Device.all.fetchAll(db))?
                .filter { $0.deviceId == deviceId }
                .map(\.id) ?? []
            return rows.filter { row in
                guard let id = row[keyPath: deviceIDKeyPath] else { return false }
                return deviceIDs.contains(id)
            }
        }) ?? []
    }

    /// Records that a sync session reached the device, updating its
    /// last-sync date.
    public func recordSync(deviceId: String, deviceName: String) async {
        try? write { db in
            guard var device = try? Self.findOrCreateDevice(in: db, deviceId: deviceId, deviceName: deviceName) else {
                return
            }
            device.lastSyncDate = Date()
            try? Device.update(device).execute(db)
        }
    }

    /// Persists the watch battery level for the device.
    public func recordBatteryLevel(_ percent: Int, deviceId: String, deviceName: String) async {
        try? write { db in
            guard var device = try? Self.findOrCreateDevice(in: db, deviceId: deviceId, deviceName: deviceName) else {
                return
            }
            device.batteryLevel = percent
            try? Device.update(device).execute(db)
        }
    }

    /// Reads the persisted dashboard stats (battery level and last-sync
    /// date) for a device, or nil values when the device is unknown.
    public func persistedStats(deviceId: String) async -> (batteryLevel: Int?, lastSyncDate: Date?) {
        let fetched: Device? = (try? read { db in
            try Self.findDevice(in: db, deviceId: deviceId)
        }) ?? nil
        guard let device = fetched else { return (nil, nil) }
        return (device.batteryLevel, device.lastSyncDate)
    }

    /// The device row with the given `deviceId`, or nil when unknown.
    private static func findDevice(in db: Database, deviceId: String) throws -> Device? {
        try Device.all.fetchAll(db).first { $0.deviceId == deviceId }
    }

    /// Fetches the device row or inserts a new one; the UNIQUE `deviceId`
    /// constraint (D3) is the backstop — on a constraint conflict the
    /// existing row is re-fetched and used.
    private static func findOrCreateDevice(in db: Database, deviceId: String, deviceName: String) throws -> Device {
        if let device = try findDevice(in: db, deviceId: deviceId) {
            return device
        }
        let newDevice = Device(deviceId: deviceId, name: deviceName)
        do {
            try Device.insert { newDevice }.execute(db)
            return newDevice
        } catch {
            guard let existing = try findDevice(in: db, deviceId: deviceId) else { throw error }
            return existing
        }
    }
}
