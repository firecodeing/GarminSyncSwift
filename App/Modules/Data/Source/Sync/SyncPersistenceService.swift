import Domain
import Foundation
import GarminCore
import GarminEntities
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
        onDataSaved: (@Sendable () -> Void)? = nil
    ) {
        databaseStorage = database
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
        for workout in try domainRows(
            deviceID: deviceID,
            deviceRows: { id in Workout.where { $0.deviceID.eq(id) } },
            standaloneRows: { Workout.where { #sql("\($0.deviceID) IS NULL") } },
            in: db
        ) {
            workoutIDByStartDate[workout.startDate] = workout.id
        }
        var lapKeys = try Set(
            existingKeys(
                deviceID: deviceID,
                keyed: { id in WorkoutLap.where { $0.deviceID.eq(id) }.select { $0.startTime } },
                standaloneKeyed: { WorkoutLap.where { #sql("\($0.deviceID) IS NULL") }.select { $0.startTime } },
                in: db
            ).compactMap { $0 }
        )
        var recordKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in ActivityRecord.where { $0.deviceID.eq(id) }.select { $0.timestamp } },
            standaloneKeyed: { ActivityRecord.where { #sql("\($0.deviceID) IS NULL") }.select { $0.timestamp } },
            in: db
        ))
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
        var timeInZoneKeys = try Set(
            existingKeys(
                deviceID: deviceID,
                keyed: { id in WorkoutTimeInZone.where { $0.deviceID.eq(id) }.select { $0.timestamp } },
                standaloneKeyed: {
                    WorkoutTimeInZone.where { #sql("\($0.deviceID) IS NULL") }.select { $0.timestamp }
                },
                in: db
            ).compactMap { $0 }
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
                deviceID: deviceID,
                deviceRows: { id in HrZoneConfigEntry.where { $0.deviceID.eq(id) } },
                standaloneRows: { HrZoneConfigEntry.where { #sql("\($0.deviceID) IS NULL") } },
                in: db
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

    /// Maps the GarminCore `SleepStage` to the persistence stage enum (DM1);
    /// Persistence does not depend on GarminCore, so the mapping lives here.
    private static func mapStage(_ stage: SleepStage) -> SleepStageEvent.Stage {
        switch stage {
        case .awake: return .awake
        case .light: return .light
        case .deep: return .deep
        case .rem: return .rem
        }
    }

    /// Maps the GarminEntities `FitEstimatedSleepStage` (which declares no
    /// raw values) to the persistence span-stage enum (Q8).
    private static func mapEstimatedStage(_ stage: FitEstimatedSleepStage) -> EstimatedSleepStageSpan.Stage {
        switch stage {
        case .awake: return .awake
        case .light: return .light
        case .deep: return .deep
        case .rem: return .rem
        case .unknown: return .unknown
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

    /// One incoming `activity_samples` column set keyed by timestamp: either
    /// a full monitoring sample or a heart-rate-only sample captured from an
    /// `hr`/`record` message. The persist merge fills NULL columns of an
    /// existing row from the incoming values and never overwrites a stored
    /// value (fill-only-nil per field).
    private struct MonitoringSamplePatch {
        let date: Date
        /// The record's activity bucket; nil = the NOT_MEASURED bucket.
        /// Part of the dedupe key: same-timestamp records from DIFFERENT
        /// activity buckets are distinct raw rows (their counters are
        /// cumulative per bucket and must both survive).
        let activityType: Int?
        let heartRate: Int?
        let calories: Double?
        let activeCalories: Int?
        let steps: Int?
        let distance: Double?
        let activeTime: Double?
        let cycles: Double?
        let ascent: Double?
        let descent: Double?
        let moderateActivityMinutes: Int?
        let vigorousActivityMinutes: Int?

        init(
            date: Date,
            activityType: Int? = nil,
            heartRate: Int? = nil,
            calories: Double? = nil,
            activeCalories: Int? = nil,
            steps: Int? = nil,
            distance: Double? = nil,
            activeTime: Double? = nil,
            cycles: Double? = nil,
            ascent: Double? = nil,
            descent: Double? = nil,
            moderateActivityMinutes: Int? = nil,
            vigorousActivityMinutes: Int? = nil
        ) {
            self.date = date
            self.activityType = activityType
            self.heartRate = heartRate
            self.calories = calories
            self.activeCalories = activeCalories
            self.steps = steps
            self.distance = distance
            self.activeTime = activeTime
            self.cycles = cycles
            self.ascent = ascent
            self.descent = descent
            self.moderateActivityMinutes = moderateActivityMinutes
            self.vigorousActivityMinutes = vigorousActivityMinutes
        }

        var hasValues: Bool {
            heartRate != nil || calories != nil || activeCalories != nil || steps != nil
                || distance != nil || activeTime != nil || cycles != nil || ascent != nil
                || descent != nil || moderateActivityMinutes != nil || vigorousActivityMinutes != nil
        }
    }

    private static func persistMonitoring(_ data: FitMonitoringData, in db: Database, deviceID: Device.ID?) throws {
        // One work list for both incoming sources: full monitoring samples
        // (all columns) and heart-rate-only samples from hr/record messages.
        var patches: [MonitoringSamplePatch] = []
        for sample in data.samples {
            guard let date = sample.date else { continue }
            patches.append(MonitoringSamplePatch(
                date: date,
                activityType: sample.activityType,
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
                vigorousActivityMinutes: sample.vigorousActivityMinutes.map { Int($0) }
            ))
        }
        for sample in data.heartRateSamples {
            guard let date = sample.timestamp else { continue }
            // Heart-rate-only patches keep bucket nil.
            patches.append(MonitoringSamplePatch(date: date, heartRate: Int(sample.heartRate)))
        }
        // The dedupe key is (timestamp, activityType): the watch writes
        // same-timestamp records from DIFFERENT activity buckets, and each
        // bucket's cumulative counter must survive as its own raw row.
        // Stored rows are fetched per distinct timestamp of the batch (one
        // indexed query each) and cached, so a later same-key patch inside
        // one batch merges into the row inserted or upgraded earlier.
        var rowsByDate: [Date: [ActivitySample]] = [:]
        for patch in patches {
            if rowsByDate[patch.date] == nil {
                rowsByDate[patch.date] = try domainRows(
                    deviceID: deviceID,
                    deviceRows: { id in
                        ActivitySample.where { $0.deviceID.eq(id) && $0.timestamp.eq(patch.date) }
                    },
                    standaloneRows: {
                        ActivitySample.where { #sql("\($0.deviceID) IS NULL") }
                            .where { $0.timestamp.eq(patch.date) }
                    },
                    in: db
                )
            }
            guard var rows = rowsByDate[patch.date] else { continue }
            if let index = rows.firstIndex(where: { $0.activityType == patch.activityType }) {
                // Already stored at this key: upgrade the row's NULL
                // columns instead of skipping, so a previously persisted
                // sparse sample picks up the values a later (richer) sync
                // carries.
                var row = rows[index]
                if Self.mergePatch(patch, into: &row) {
                    rows[index] = row
                    rowsByDate[patch.date] = rows
                    try ActivitySample.update(row).execute(db)
                }
                continue
            }
            let sample = ActivitySample(
                timestamp: patch.date,
                activityType: patch.activityType,
                heartRate: patch.heartRate,
                calories: patch.calories,
                activeCalories: patch.activeCalories,
                steps: patch.steps,
                distance: patch.distance,
                activeTime: patch.activeTime,
                cycles: patch.cycles,
                ascent: patch.ascent,
                descent: patch.descent,
                moderateActivityMinutes: patch.moderateActivityMinutes,
                vigorousActivityMinutes: patch.vigorousActivityMinutes,
                deviceID: deviceID
            )
            try ActivitySample.insert { sample }.execute(db)
            rows.append(sample)
            rowsByDate[patch.date] = rows
        }
        var restingHeartRateKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in RestingHeartRateEntry.where { $0.deviceID.eq(id) }.select { $0.date } },
            standaloneKeyed: { RestingHeartRateEntry.where { #sql("\($0.deviceID) IS NULL") }.select { $0.date } },
            in: db
        ))
        for sample in data.restingHeartRates {
            guard let date = sample.date else { continue }
            // DM4: at least one of the two FIT values must be present; the
            // table's CHECK constraint is the backstop.
            guard sample.restingHeartRate != nil || sample.currentDayRestingHeartRate != nil else { continue }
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
        var restingMetabolicRateKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in RestingMetabolicRateEntry.where { $0.deviceID.eq(id) }.select { $0.date } },
            standaloneKeyed: {
                RestingMetabolicRateEntry.where { #sql("\($0.deviceID) IS NULL") }.select { $0.date }
            },
            in: db
        ))
        for sample in data.restingMetabolicRates {
            guard let date = sample.date, let rate = sample.restingMetabolicRate else { continue }
            if restingMetabolicRateKeys.contains(date) { continue }
            try RestingMetabolicRateEntry.insert {
                RestingMetabolicRateEntry(
                    date: date,
                    restingMetabolicRate: Int(rate),
                    deviceID: deviceID
                )
            }
            .execute(db)
            restingMetabolicRateKeys.insert(date)
        }
        var stressKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in StressSample.where { $0.deviceID.eq(id) }.select { $0.timestamp } },
            standaloneKeyed: { StressSample.where { #sql("\($0.deviceID) IS NULL") }.select { $0.timestamp } },
            in: db
        ))
        for sample in data.stresses {
            guard let timestamp = sample.timestamp, let value = sample.value else { continue }
            if stressKeys.contains(timestamp) { continue }
            try StressSample.insert {
                StressSample(timestamp: timestamp, value: Int(value), deviceID: deviceID)
            }
            .execute(db)
            stressKeys.insert(timestamp)
        }
        var bodyBatteryKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in BodyBatterySample.where { $0.deviceID.eq(id) }.select { $0.timestamp } },
            standaloneKeyed: { BodyBatterySample.where { #sql("\($0.deviceID) IS NULL") }.select { $0.timestamp } },
            in: db
        ))
        for sample in data.bodyBatterySamples {
            guard let timestamp = sample.timestamp else { continue }
            if bodyBatteryKeys.contains(timestamp) { continue }
            try BodyBatterySample.insert {
                BodyBatterySample(timestamp: timestamp, level: sample.level, deviceID: deviceID)
            }
            .execute(db)
            bodyBatteryKeys.insert(timestamp)
        }
        var spo2Keys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in Spo2Sample.where { $0.deviceID.eq(id) }.select { $0.timestamp } },
            standaloneKeyed: { Spo2Sample.where { #sql("\($0.deviceID) IS NULL") }.select { $0.timestamp } },
            in: db
        ))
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
        var respirationRateKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in RespirationRateSample.where { $0.deviceID.eq(id) }.select { $0.timestamp } },
            standaloneKeyed: {
                RespirationRateSample.where { #sql("\($0.deviceID) IS NULL") }.select { $0.timestamp }
            },
            in: db
        ))
        for sample in data.respirationRateSamples {
            guard let timestamp = sample.timestamp, let rate = sample.rate else { continue }
            if respirationRateKeys.contains(timestamp) { continue }
            try RespirationRateSample.insert {
                RespirationRateSample(timestamp: timestamp, rate: rate, deviceID: deviceID)
            }
            .execute(db)
            respirationRateKeys.insert(timestamp)
        }
        var hrvKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in HrvSample.where { $0.deviceID.eq(id) }.select { $0.timestamp } },
            standaloneKeyed: { HrvSample.where { #sql("\($0.deviceID) IS NULL") }.select { $0.timestamp } },
            in: db
        ))
        for sample in data.hrvSamples {
            guard let timestamp = sample.timestamp, let value = sample.value else { continue }
            if hrvKeys.contains(timestamp) { continue }
            try HrvSample.insert { HrvSample(timestamp: timestamp, value: value, deviceID: deviceID) }.execute(db)
            hrvKeys.insert(timestamp)
        }
        var batteryKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in DeviceBatterySampleEntry.where { $0.deviceID.eq(id) }.select { $0.timestamp } },
            standaloneKeyed: {
                DeviceBatterySampleEntry.where { #sql("\($0.deviceID) IS NULL") }.select { $0.timestamp }
            },
            in: db
        ))
        for sample in data.batterySamples {
            guard let timestamp = sample.timestamp, let capacity = sample.capacity else { continue }
            if batteryKeys.contains(timestamp) { continue }
            try DeviceBatterySampleEntry.insert {
                DeviceBatterySampleEntry(
                    timestamp: timestamp,
                    level: Int(capacity),
                    deviceID: deviceID
                )
            }
            .execute(db)
            batteryKeys.insert(timestamp)
        }
        // Q8: one dedup + insert loop per newly parsed monitoring sample
        // array, keyed by timestamp per device.
        var vo2MaxKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in Vo2MaxSample.where { $0.deviceID.eq(id) }.select { $0.timestamp } },
            standaloneKeyed: { Vo2MaxSample.where { #sql("\($0.deviceID) IS NULL") }.select { $0.timestamp } },
            in: db
        ))
        for sample in data.vo2MaxSamples {
            guard let timestamp = sample.timestamp else { continue }
            if vo2MaxKeys.contains(timestamp) { continue }
            try Vo2MaxSample.insert {
                Vo2MaxSample(
                    timestamp: timestamp,
                    vo2Max: sample.vo2Max,
                    category: sample.category.flatMap { Vo2MaxSample.Category(rawValue: Int($0.rawValue)) },
                    deviceID: deviceID
                )
            }
            .execute(db)
            vo2MaxKeys.insert(timestamp)
        }
        var hillScoreKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in HillScoreSample.where { $0.deviceID.eq(id) }.select { $0.timestamp } },
            standaloneKeyed: { HillScoreSample.where { #sql("\($0.deviceID) IS NULL") }.select { $0.timestamp } },
            in: db
        ))
        for sample in data.hillScores {
            guard let timestamp = sample.timestamp else { continue }
            if hillScoreKeys.contains(timestamp) { continue }
            try HillScoreSample.insert {
                HillScoreSample(
                    timestamp: timestamp,
                    hillEndurance: sample.hillEndurance,
                    hillScore: sample.hillScore,
                    hillStrength: sample.hillStrength,
                    level: sample.level,
                    deviceID: deviceID
                )
            }
            .execute(db)
            hillScoreKeys.insert(timestamp)
        }
        var trainingReadinessKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in TrainingReadinessSample.where { $0.deviceID.eq(id) }.select { $0.timestamp } },
            standaloneKeyed: {
                TrainingReadinessSample.where { #sql("\($0.deviceID) IS NULL") }.select { $0.timestamp }
            },
            in: db
        ))
        for sample in data.trainingReadinessSamples {
            guard let timestamp = sample.timestamp else { continue }
            if trainingReadinessKeys.contains(timestamp) { continue }
            try TrainingReadinessSample.insert {
                TrainingReadinessSample(
                    timestamp: timestamp,
                    trainingReadiness: sample.trainingReadiness,
                    level: sample.level,
                    deviceID: deviceID
                )
            }
            .execute(db)
            trainingReadinessKeys.insert(timestamp)
        }
        var recoveryTimeKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in RecoveryTimeSample.where { $0.deviceID.eq(id) }.select { $0.timestamp } },
            standaloneKeyed: {
                RecoveryTimeSample.where { #sql("\($0.deviceID) IS NULL") }.select { $0.timestamp }
            },
            in: db
        ))
        for sample in data.recoveryTimeSamples {
            guard let timestamp = sample.timestamp else { continue }
            if recoveryTimeKeys.contains(timestamp) { continue }
            try RecoveryTimeSample.insert {
                RecoveryTimeSample(timestamp: timestamp, recoveryMinutes: sample.recoveryMinutes, deviceID: deviceID)
            }
            .execute(db)
            recoveryTimeKeys.insert(timestamp)
        }
        var enduranceScoreKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in EnduranceScoreSample.where { $0.deviceID.eq(id) }.select { $0.timestamp } },
            standaloneKeyed: {
                EnduranceScoreSample.where { #sql("\($0.deviceID) IS NULL") }.select { $0.timestamp }
            },
            in: db
        ))
        for sample in data.enduranceScoreSamples {
            guard let timestamp = sample.timestamp else { continue }
            if enduranceScoreKeys.contains(timestamp) { continue }
            try EnduranceScoreSample.insert {
                EnduranceScoreSample(
                    timestamp: timestamp,
                    enduranceScore: sample.enduranceScore,
                    level: sample.level,
                    deviceID: deviceID
                )
            }
            .execute(db)
            enduranceScoreKeys.insert(timestamp)
        }
        var functionalMetricsKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in FunctionalMetricsSample.where { $0.deviceID.eq(id) }.select { $0.timestamp } },
            standaloneKeyed: {
                FunctionalMetricsSample.where { #sql("\($0.deviceID) IS NULL") }.select { $0.timestamp }
            },
            in: db
        ))
        for sample in data.functionalMetricsSamples {
            guard let timestamp = sample.timestamp else { continue }
            if functionalMetricsKeys.contains(timestamp) { continue }
            try FunctionalMetricsSample.insert {
                FunctionalMetricsSample(
                    timestamp: timestamp,
                    cyclingLactateThresholdHr: sample.cyclingLactateThresholdHr,
                    functionalThresholdPower: sample.functionalThresholdPower,
                    runningLactateThresholdHr: sample.runningLactateThresholdHr,
                    runningThresholdPower: sample.runningThresholdPower,
                    deviceID: deviceID
                )
            }
            .execute(db)
            functionalMetricsKeys.insert(timestamp)
        }
        var trainingStatusKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in TrainingStatusSample.where { $0.deviceID.eq(id) }.select { $0.timestamp } },
            standaloneKeyed: {
                TrainingStatusSample.where { #sql("\($0.deviceID) IS NULL") }.select { $0.timestamp }
            },
            in: db
        ))
        for sample in data.trainingStatusSamples {
            guard let timestamp = sample.timestamp else { continue }
            if trainingStatusKeys.contains(timestamp) { continue }
            try TrainingStatusSample.insert {
                TrainingStatusSample(
                    timestamp: timestamp,
                    status: sample.status.flatMap { TrainingStatusSample.Status(rawValue: $0.rawValue) },
                    deviceID: deviceID
                )
            }
            .execute(db)
            trainingStatusKeys.insert(timestamp)
        }
        var diveReadinessKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in DiveReadinessSample.where { $0.deviceID.eq(id) }.select { $0.timestamp } },
            standaloneKeyed: {
                DiveReadinessSample.where { #sql("\($0.deviceID) IS NULL") }.select { $0.timestamp }
            },
            in: db
        ))
        for sample in data.diveReadinessSamples {
            guard let timestamp = sample.timestamp else { continue }
            if diveReadinessKeys.contains(timestamp) { continue }
            try DiveReadinessSample.insert {
                DiveReadinessSample(timestamp: timestamp, diveReadiness: sample.diveReadiness, deviceID: deviceID)
            }
            .execute(db)
            diveReadinessKeys.insert(timestamp)
        }
    }

    /// Fills the NULL columns of the stored `activity_samples` row at the
    /// patch's dedupe key — (`patch.date`, `patch.activityType`) — from the
    /// incoming patch. Stored non-NULL values always win, so a re-sent
    /// sparse file never clobbers richer data and the merge is
    /// order-independent within a batch. Returns whether the row changed.
    private static func mergePatch(
        _ patch: MonitoringSamplePatch,
        into row: inout ActivitySample
    ) -> Bool {
        guard patch.hasValues else { return false }
        var changed = false
        if row.heartRate == nil, let value = patch.heartRate {
            row.heartRate = value
            changed = true
        }
        if row.calories == nil, let value = patch.calories {
            row.calories = value
            changed = true
        }
        if row.activeCalories == nil, let value = patch.activeCalories {
            row.activeCalories = value
            changed = true
        }
        if row.steps == nil, let value = patch.steps {
            row.steps = value
            changed = true
        }
        if row.distance == nil, let value = patch.distance {
            row.distance = value
            changed = true
        }
        if row.activeTime == nil, let value = patch.activeTime {
            row.activeTime = value
            changed = true
        }
        if row.cycles == nil, let value = patch.cycles {
            row.cycles = value
            changed = true
        }
        if row.ascent == nil, let value = patch.ascent {
            row.ascent = value
            changed = true
        }
        if row.descent == nil, let value = patch.descent {
            row.descent = value
            changed = true
        }
        if row.moderateActivityMinutes == nil, let value = patch.moderateActivityMinutes {
            row.moderateActivityMinutes = value
            changed = true
        }
        if row.vigorousActivityMinutes == nil, let value = patch.vigorousActivityMinutes {
            row.vigorousActivityMinutes = value
            changed = true
        }
        return changed
    }

    /// Persists the goals the watch synced: the user's current Garmin Connect
    /// goals. Goals are state, not history — the device's rows are replaced
    /// wholesale on every goals sync, so a changed goal value lands even
    /// when its start date is unchanged.
    private static func persistGoals(_ data: FitGoalsData, in db: Database, deviceID: Device.ID?) throws {
        try deleteDomainRows(
            deviceID: deviceID,
            deviceRows: { id in GoalEntry.where { $0.deviceID.eq(id) } },
            standaloneRows: { GoalEntry.where { #sql("\($0.deviceID) IS NULL") } },
            in: db
        )
        for sample in data.samples {
            // DM2: the FIT goal type maps to the persistence enum;
            // `Goal.invalid` (0xFF) has no case and is skipped.
            guard let type = sample.type, let goalType = GoalEntry.GoalType(rawValue: Int(type.rawValue)) else {
                continue
            }
            try GoalEntry.insert {
                GoalEntry(
                    type: goalType,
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
            deviceID: deviceID,
            deviceRows: { id in UserProfileEntry.where { $0.deviceID.eq(id) } },
            standaloneRows: { UserProfileEntry.where { #sql("\($0.deviceID) IS NULL") } },
            in: db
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

    /// Deletes every row in `deviceID`'s domain of the query's table (the
    /// device's rows, or the standalone rows when nil), one row per delete
    /// as before: the state tables (goals, user profile, HR zone configs)
    /// are replaced wholesale so the latest sync wins.
    private static func deleteDomainRows<Q: SelectStatement>(
        deviceID: Device.ID?,
        deviceRows: (Device.ID) -> Q,
        standaloneRows: () -> Q,
        in db: Database
    ) throws
        where Q.QueryValue == (), Q.Joins == (), Q.From: PrimaryKeyedTable, Q.From.QueryOutput == Q.From
    {
        for row in try domainRows(
            deviceID: deviceID,
            deviceRows: deviceRows,
            standaloneRows: standaloneRows,
            in: db
        ) {
            try Q.From.delete(row).execute(db)
        }
    }

    /// The rows already stored in `deviceID`'s domain of the query's table
    /// (the device's rows, or the standalone rows when nil), fetched with
    /// the device predicate in SQL so only matching rows are decoded. The
    /// two closures build the same shaped query for the two dedup domains;
    /// a single generic helper over the table type cannot satisfy the typed
    /// DSL's associated-type constraints, so each call site spells its
    /// table's predicate itself.
    private static func domainRows<Q: SelectStatement>(
        deviceID: Device.ID?,
        deviceRows: (Device.ID) -> Q,
        standaloneRows: () -> Q,
        in db: Database
    ) throws -> [Q.From.QueryOutput]
        where Q.QueryValue == (), Q.Joins == ()
    {
        let query = if let deviceID { deviceRows(deviceID) } else { standaloneRows() }
        return try query.fetchAll(db)
    }

    private static func persistSleep(_ data: FitSleepData, in db: Database, deviceID: Device.ID?) throws {
        var sessionKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in SleepSession.where { $0.deviceID.eq(id) }.select { $0.startDate } },
            standaloneKeyed: { SleepSession.where { #sql("\($0.deviceID) IS NULL") }.select { $0.startDate } },
            in: db
        ))
        if let session = data.session {
            // The night's stage events are replaced wholesale: a re-sent
            // sleep file carries the watch's authoritative whole-night
            // stage picture, and the rows already stored may come from an
            // older parse of the same file — merging the two by start
            // date would mix stale and fresh blocks. The session's
            // duration aggregates are then recomputed from the new event
            // set, so the hero "asleep" number and the hypnogram always
            // describe the same data.
            let window = session.inBedStartDate...session.inBedEndDate
            for row in try domainRows(
                deviceID: deviceID,
                deviceRows: { id in
                    SleepStageEvent.where { $0.deviceID.eq(id) }
                        .where { $0.startDate >= window.lowerBound && $0.startDate <= window.upperBound }
                },
                standaloneRows: {
                    SleepStageEvent.where { #sql("\($0.deviceID) IS NULL") }
                        .where { $0.startDate >= window.lowerBound && $0.startDate <= window.upperBound }
                },
                in: db
            ) {
                try SleepStageEvent.delete(row).execute(db)
            }
            var nightEvents: [(startDate: Date, endDate: Date, stage: SleepStageEvent.Stage)] = []
            for event in session.events {
                let stage = Self.mapStage(event.stage)
                try SleepStageEvent.insert {
                    SleepStageEvent(
                        startDate: event.startDate,
                        endDate: event.endDate,
                        stage: stage,
                        deviceID: deviceID
                    )
                }
                .execute(db)
                nightEvents.append(
                    (startDate: event.startDate, endDate: event.endDate, stage: stage)
                )
            }

            var deepDuration = 0.0
            var lightDuration = 0.0
            var remDuration = 0.0
            var awakeDuration = 0.0
            for event in nightEvents {
                let duration = max(event.endDate.timeIntervalSince(event.startDate), 0)
                switch event.stage {
                case .deep: deepDuration += duration
                case .light: lightDuration += duration
                case .rem: remDuration += duration
                case .awake: awakeDuration += duration
                }
            }
            let overallScore = data.assessments.last?.overallScore.map { Int($0) }
            if sessionKeys.contains(session.inBedStartDate) {
                if var existing = try domainRows(
                    deviceID: deviceID,
                    deviceRows: { id in
                        SleepSession.where { $0.deviceID.eq(id) && $0.startDate.eq(session.inBedStartDate) }
                    },
                    standaloneRows: {
                        SleepSession.where { #sql("\($0.deviceID) IS NULL") }
                            .where { $0.startDate.eq(session.inBedStartDate) }
                    },
                    in: db
                ).first {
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
        var assessmentKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in SleepAssessmentEntry.where { $0.deviceID.eq(id) }.select { $0.date } },
            standaloneKeyed: { SleepAssessmentEntry.where { #sql("\($0.deviceID) IS NULL") }.select { $0.date } },
            in: db
        ))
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
        var disruptionKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in SleepDisruptionEntry.where { $0.deviceID.eq(id) }.select { $0.date } },
            standaloneKeyed: { SleepDisruptionEntry.where { #sql("\($0.deviceID) IS NULL") }.select { $0.date } },
            in: db
        ))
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
        // Q8: the estimated nights of a watch that does not stage sleep,
        // each with its stage spans in the owned child table, keyed by
        // onset date per device.
        var estimatedSessionKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in EstimatedSleepSession.where { $0.deviceID.eq(id) }.select { $0.onset } },
            standaloneKeyed: {
                EstimatedSleepSession.where { #sql("\($0.deviceID) IS NULL") }.select { $0.onset }
            },
            in: db
        ))
        for session in data.estimatedSessions {
            if estimatedSessionKeys.contains(session.onset) { continue }
            let persisted = EstimatedSleepSession(
                onset: session.onset,
                end: session.end,
                inProgress: session.inProgress,
                sleepMinutes: session.sleepMinutes,
                awakeMinutes: session.awakeMinutes,
                unknownMinutes: session.unknownMinutes,
                deepThreshold: Double(session.deepThreshold),
                remThreshold: Double(session.remThreshold),
                deviceID: deviceID
            )
            try EstimatedSleepSession.insert { persisted }.execute(db)
            for span in session.stages {
                try EstimatedSleepStageSpan.insert {
                    EstimatedSleepStageSpan(
                        sessionID: persisted.id,
                        startDate: span.start,
                        endDate: span.end,
                        stage: Self.mapEstimatedStage(span.stage)
                    )
                }
                .execute(db)
            }
            estimatedSessionKeys.insert(session.onset)
        }
        var restlessKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in SleepRestlessMomentsSample.where { $0.deviceID.eq(id) }.select { $0.timestamp } },
            standaloneKeyed: {
                SleepRestlessMomentsSample.where { #sql("\($0.deviceID) IS NULL") }.select { $0.timestamp }
            },
            in: db
        ))
        for sample in data.restlessMoments {
            guard let timestamp = sample.timestamp else { continue }
            if restlessKeys.contains(timestamp) { continue }
            try SleepRestlessMomentsSample.insert {
                SleepRestlessMomentsSample(
                    timestamp: timestamp,
                    restlessMomentsCount: sample.restlessMomentsCount,
                    deviceID: deviceID
                )
            }
            .execute(db)
            restlessKeys.insert(timestamp)
        }
        // Q8: one row per minute of the raw sleep stream, keyed by time
        // per device.
        var rawMinuteKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in RawSleepMinute.where { $0.deviceID.eq(id) }.select { $0.time } },
            standaloneKeyed: { RawSleepMinute.where { #sql("\($0.deviceID) IS NULL") }.select { $0.time } },
            in: db
        ))
        for minute in data.rawMinutes {
            if rawMinuteKeys.contains(minute.time) { continue }
            guard let kind = RawSleepMinute.Kind(rawValue: minute.kind.rawValue) else { continue }
            try RawSleepMinute.insert {
                RawSleepMinute(
                    time: minute.time,
                    kind: kind,
                    movement: Double(minute.movement),
                    heartRate: minute.heartRate.map { Double($0) },
                    deviceID: deviceID
                )
            }
            .execute(db)
            rawMinuteKeys.insert(minute.time)
        }
    }

    private static func persistHrv(_ data: FitHrvData, in db: Database, deviceID: Device.ID?) throws {
        var summaryKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in HrvSummaryEntry.where { $0.deviceID.eq(id) }.select { $0.date } },
            standaloneKeyed: { HrvSummaryEntry.where { #sql("\($0.deviceID) IS NULL") }.select { $0.date } },
            in: db
        ))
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
        var sampleKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in HrvSample.where { $0.deviceID.eq(id) }.select { $0.timestamp } },
            standaloneKeyed: { HrvSample.where { #sql("\($0.deviceID) IS NULL") }.select { $0.timestamp } },
            in: db
        ))
        for sample in data.hrvSamples {
            guard let timestamp = sample.timestamp, let value = sample.value else { continue }
            if sampleKeys.contains(timestamp) { continue }
            try HrvSample.insert { HrvSample(timestamp: timestamp, value: value, deviceID: deviceID) }.execute(db)
            sampleKeys.insert(timestamp)
        }
    }

    private static func persistVitals(_ data: FitVitalsData, in db: Database, deviceID: Device.ID?) throws {
        var weightKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in WeightEntry.where { $0.deviceID.eq(id) }.select { $0.date } },
            standaloneKeyed: { WeightEntry.where { #sql("\($0.deviceID) IS NULL") }.select { $0.date } },
            in: db
        ))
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
        var bloodPressureKeys = try Set(existingKeys(
            deviceID: deviceID,
            keyed: { id in BloodPressureEntry.where { $0.deviceID.eq(id) }.select { $0.date } },
            standaloneKeyed: { BloodPressureEntry.where { #sql("\($0.deviceID) IS NULL") }.select { $0.date } },
            in: db
        ))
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

    /// Fetches the dedup keys (dates) already stored in `deviceID`'s domain
    /// of the query's table, so re-downloaded files skip rows that already
    /// exist: the device's rows when linked, the standalone rows (whose
    /// device foreign key is nil) for the explicit "No device" import. The
    /// two closures build the same key-only query for the two domains; a
    /// single generic helper over the table type cannot satisfy the typed
    /// DSL's associated-type constraints, so each call site spells its
    /// table's key column itself. `keyed` receives the device's UUID.
    private static func existingKeys<Q: Statement>(
        deviceID: Device.ID?,
        keyed: (Device.ID) -> Q,
        standaloneKeyed: () -> Q,
        in db: Database
    ) throws -> [Q.QueryValue.QueryOutput] where Q.QueryValue: QueryRepresentable {
        let query = if let deviceID { keyed(deviceID) } else { standaloneKeyed() }
        return try query.fetchAll(db)
    }

    /// Fetches every row of the typed query on this actor's database, or an
    /// empty list when the fetch fails so the UI can show its placeholder
    /// rows. The query carries its filters in SQL, so only matching rows
    /// are decoded instead of the whole table.
    internal func fetchRows<Q: SelectStatement>(_ query: Q) -> [Q.From.QueryOutput]
        where Q.QueryValue == (), Q.Joins == ()
    {
        (try? read { db in try query.fetchAll(db) }) ?? []
    }

    /// The UUID of the device row with the given `deviceId`, resolved with a
    /// single typed lookup: `devices.deviceId` is UNIQUE (D3), so at most
    /// one row matches. The query extensions resolve it once per read and
    /// push it into the SQL `WHERE` clause instead of decoding whole
    /// tables.
    internal static func deviceUUID(deviceId: String, in db: Database) throws -> Device.ID? {
        try Device.where { $0.deviceId.eq(deviceId) }.limit(1).fetchOne(db)?.id
    }

    /// The UUID of the device row with the given `deviceId`, or nil when the
    /// device is unknown (child rows of a deleted device have a nil foreign
    /// key, so no row matches).
    internal func deviceUUID(deviceId: String) async -> Device.ID? {
        (try? read { db in try Self.deviceUUID(deviceId: deviceId, in: db) }) ?? nil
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

    /// The device row with the given `deviceId`, or nil when unknown. A
    /// single typed lookup — `devices.deviceId` is UNIQUE (D3).
    internal static func findDevice(in db: Database, deviceId: String) throws -> Device? {
        try Device.where { $0.deviceId.eq(deviceId) }.limit(1).fetchOne(db)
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
