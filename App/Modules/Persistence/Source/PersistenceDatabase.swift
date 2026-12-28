import Foundation
import SQLiteData

/// Factory for the SQLiteData database queue that backs the `Persistence`
/// store.
///
/// The store is local-only (D1): the queue wraps a SQLite file, or an
/// in-memory database when no path is given (tests). The complete schema is
/// defined directly here with GRDB's Swift DDL API — table definition SQL is
/// frozen in time (Q1: no existing installs, no data migration), so
/// constraints such as the UNIQUE `devices.deviceId` (D3), the foreign keys
/// with ON DELETE SET NULL, and the resting-heart-rate CHECK live here, next
/// to the `@Table` structs they constrain. The `@Table` macros stay the
/// type-safe query/mapping layer; they cannot express constraints.
///
/// Columns added to an existing table after the store was created are
/// applied by the additive, idempotent `migrateSchema` step (the
/// `.ifNotExists` creation never alters an existing table); existing rows
/// read a newly added column as NULL.
///
/// Every statement uses the `.ifNotExists` option (N1): the app and the
/// widget extension share the same `persistence.sqlite` file and both call
/// `makeQueue(path:)`, so re-running the schema definition on an
/// already-initialized file is a no-op instead of an error.
public enum PersistenceDatabase {
    /// Creates a database queue at `path`, or an independent in-memory queue
    /// when `path` is nil, and creates the store's tables.
    ///
    /// File-backed queues (the shared app/widget store) are opened in WAL
    /// journal mode with a retry busy mode (A5): the app is the writer and
    /// the widget extension reads from a separate process, so a widget read
    /// during an app write transaction must succeed instead of failing with
    /// an immediate `SQLITE_BUSY` (R3.6). WAL is a persistent property of the
    /// database file. In-memory test queues keep the GRDB defaults.
    public static func makeQueue(path: String? = nil) throws -> DatabaseQueue {
        let queue: DatabaseQueue
        if let path {
            var configuration = Configuration()
            configuration.journalMode = .wal
            configuration.busyMode = .timeout(5)
            queue = try DatabaseQueue(path: path, configuration: configuration)
        } else {
            queue = try DatabaseQueue(named: nil)
        }
        // The schema definition runs once inside a single write transaction;
        // every statement is `.ifNotExists`, so a second `makeQueue(path:)`
        // on the same file (the widget process opening the shared store
        // after the app) is a no-op instead of an error. The write
        // transaction serializes concurrent schema creation between the two
        // processes under SQLite locking with the busy timeout.
        try queue.write { db in
            try createSchema(in: db)
            try migrateSchema(in: db)
        }
        return queue
    }

    /// Additive, idempotent schema migrations for stores created by an
    /// older binary: the `.ifNotExists` table creation never alters an
    /// existing table, so a column added after the store existed is applied
    /// here. SQLite supports ADD COLUMN on STRICT tables; existing rows read
    /// the new column as NULL.
    private static func migrateSchema(in db: Database) throws {
        let columns = try String.fetchAll(
            db,
            sql: "SELECT name FROM pragma_table_info('activity_samples')"
        )
        guard !columns.contains("activityType") else { return }
        try db.alter(table: "activity_samples") { t in
            t.add(column: "activityType", .integer)
        }
    }

    /// The complete store schema: 38 tables and 33 indexes. Every table is
    /// STRICT and every statement is idempotent (`.ifNotExists`).
    private static func createSchema(in db: Database) throws {
        // devices
        try db.create(table: "devices", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("deviceId", .text).notNull().unique()
            t.column("name", .text).notNull()
            t.column("productName", .text)
            t.column("firmwareVersion", .text)
            t.column("lastSyncDate", .text)
            t.column("batteryLevel", .integer)
        }
        // pai_scores
        try db.create(table: "pai_scores", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("date", .text).notNull().unique()
            t.column("value", .real).notNull()
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // activity_samples
        try db.create(table: "activity_samples", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("timestamp", .text).notNull()
            t.column("activityType", .integer)
            t.column("heartRate", .integer)
            t.column("calories", .real)
            t.column("activeCalories", .integer)
            t.column("steps", .integer)
            t.column("distance", .real)
            t.column("activeTime", .real)
            t.column("cycles", .real)
            t.column("ascent", .real)
            t.column("descent", .real)
            t.column("moderateActivityMinutes", .integer)
            t.column("vigorousActivityMinutes", .integer)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // workouts
        try db.create(table: "workouts", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("title", .text).notNull()
            t.column("sport", .text)
            t.column("subSport", .text)
            t.column("startDate", .text).notNull()
            t.column("endDate", .text)
            t.column("distance", .real)
            t.column("duration", .real)
            t.column("averageHeartRate", .integer)
            t.column("maxHeartRate", .integer)
            t.column("calories", .integer)
            t.column("averageSpeed", .real)
            t.column("maxSpeed", .real)
            t.column("averagePower", .integer)
            t.column("maxPower", .integer)
            t.column("normalizedPower", .integer)
            t.column("averageCadence", .integer)
            t.column("totalAscent", .integer)
            t.column("totalDescent", .integer)
            t.column("totalTrainingEffect", .real)
            t.column("trainingStressScore", .real)
            t.column("intensityFactor", .real)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // workout_laps
        try db.create(table: "workout_laps", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("startTime", .text)
            t.column("duration", .real)
            t.column("distance", .real)
            t.column("averageHeartRate", .integer)
            t.column("maxHeartRate", .integer)
            t.column("workoutID", .text).references("workouts", onDelete: .setNull)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // activity_records
        try db.create(table: "activity_records", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("timestamp", .text).notNull()
            t.column("heartRate", .integer)
            t.column("cadence", .integer)
            t.column("distance", .real)
            t.column("speed", .real)
            t.column("power", .integer)
            t.column("altitude", .real)
            t.column("temperature", .integer)
            t.column("latitude", .real)
            t.column("longitude", .real)
            t.column("workoutID", .text).references("workouts", onDelete: .setNull)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // sleep_sessions
        try db.create(table: "sleep_sessions", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("startDate", .text).notNull()
            t.column("endDate", .text)
            t.column("deepDuration", .real).notNull()
            t.column("lightDuration", .real).notNull()
            t.column("remDuration", .real).notNull()
            t.column("awakeDuration", .real).notNull()
            t.column("overallScore", .integer)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // sleep_stage_events
        try db.create(table: "sleep_stage_events", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("startDate", .text).notNull()
            t.column("endDate", .text).notNull()
            t.column("stage", .text).notNull()
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // stress_samples
        try db.create(table: "stress_samples", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("timestamp", .text).notNull()
            t.column("value", .integer).notNull()
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // body_battery_samples
        try db.create(table: "body_battery_samples", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("timestamp", .text).notNull()
            t.column("level", .integer)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // spo2_samples
        try db.create(table: "spo2_samples", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("timestamp", .text).notNull()
            t.column("reading", .integer)
            t.column("confidence", .integer)
            t.column("mode", .text)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // respiration_rate_samples
        try db.create(table: "respiration_rate_samples", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("timestamp", .text).notNull()
            t.column("rate", .real).notNull()
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // hrv_samples
        try db.create(table: "hrv_samples", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("timestamp", .text).notNull()
            t.column("value", .real).notNull()
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // resting_heart_rate_entries
        try db.create(table: "resting_heart_rate_entries", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("date", .text).notNull()
            t.column("restingHeartRate", .integer)
            t.column("currentDayRestingHeartRate", .integer)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
            // Backstop for the at-least-one rule (DM4): the persist loop
            // skips samples where both FIT values are missing.
            t.check(sql: "restingHeartRate IS NOT NULL OR currentDayRestingHeartRate IS NOT NULL")
        }
        // resting_metabolic_rate_entries
        try db.create(table: "resting_metabolic_rate_entries", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("date", .text).notNull()
            t.column("restingMetabolicRate", .integer).notNull()
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // sleep_assessment_entries
        try db.create(table: "sleep_assessment_entries", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("date", .text).notNull()
            t.column("overallScore", .integer)
            t.column("deepScore", .integer)
            t.column("lightScore", .integer)
            t.column("remScore", .integer)
            t.column("awakeScore", .integer)
            t.column("durationScore", .integer)
            t.column("qualityScore", .integer)
            t.column("recoveryScore", .integer)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // sleep_disruption_entries
        try db.create(table: "sleep_disruption_entries", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("date", .text).notNull()
            t.column("severity", .integer)
            t.column("overnight", .integer).notNull()
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // hrv_summary_entries
        try db.create(table: "hrv_summary_entries", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("date", .text).notNull()
            t.column("weeklyAverage", .real)
            t.column("lastNightAverage", .real)
            t.column("baselineLowUpper", .real)
            t.column("baselineBalancedLower", .real)
            t.column("baselineBalancedUpper", .real)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // weight_entries
        try db.create(table: "weight_entries", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("date", .text).notNull()
            t.column("weight", .real)
            t.column("percentFat", .real)
            t.column("bmi", .real)
            t.column("muscleMass", .real)
            t.column("boneMass", .real)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // blood_pressure_entries
        try db.create(table: "blood_pressure_entries", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("date", .text).notNull()
            t.column("systolic", .integer)
            t.column("diastolic", .integer)
            t.column("meanArterialPressure", .integer)
            t.column("heartRate", .integer)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // workout_time_in_zones
        try db.create(table: "workout_time_in_zones", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("timestamp", .text)
            t.column("zone1", .real)
            t.column("zone2", .real)
            t.column("zone3", .real)
            t.column("zone4", .real)
            t.column("zone5", .real)
            t.column("workoutID", .text).references("workouts", onDelete: .setNull)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // goal_entries
        try db.create(table: "goal_entries", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("type", .integer).notNull()
            t.column("value", .real)
            t.column("targetValue", .real)
            t.column("recurrence", .integer)
            t.column("enabled", .integer)
            t.column("startDate", .text)
            t.column("endDate", .text)
            t.column("sport", .text)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // user_profile_entries
        try db.create(table: "user_profile_entries", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("date", .text)
            t.column("gender", .text)
            t.column("age", .integer)
            t.column("height", .real)
            t.column("weight", .real)
            t.column("restingHeartRate", .integer)
            t.column("maxHeartRate", .integer)
            t.column("maxRunningHeartRate", .integer)
            t.column("maxBikingHeartRate", .integer)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // battery_samples
        try db.create(table: "battery_samples", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("timestamp", .text).notNull()
            t.column("level", .integer).notNull()
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // hr_zone_configs
        try db.create(table: "hr_zone_configs", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("maxHeartRate", .integer)
            t.column("thresholdHeartRate", .integer)
            t.column("boundary1", .integer)
            t.column("boundary2", .integer)
            t.column("boundary3", .integer)
            t.column("boundary4", .integer)
            t.column("boundary5", .integer)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // device_registration (Q7): single-row table keyed by a fixed
        // sentinel id; replaces the UserDefaults registration state.
        try db.create(table: "device_registration", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("hasRegisteredDevice", .integer).notNull()
            t.column("lastConnectedDeviceId", .text)
        }
        // vo2_max_samples (Q8)
        try db.create(table: "vo2_max_samples", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("timestamp", .text).notNull()
            t.column("vo2Max", .real)
            t.column("category", .integer)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // hill_score_samples (Q8)
        try db.create(table: "hill_score_samples", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("timestamp", .text).notNull()
            t.column("hillEndurance", .integer)
            t.column("hillScore", .integer)
            t.column("hillStrength", .integer)
            t.column("level", .integer)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // training_readiness_samples (Q8)
        try db.create(table: "training_readiness_samples", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("timestamp", .text).notNull()
            t.column("trainingReadiness", .integer)
            t.column("level", .integer)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // recovery_time_samples (Q8)
        try db.create(table: "recovery_time_samples", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("timestamp", .text).notNull()
            t.column("recoveryMinutes", .integer)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // endurance_score_samples (Q8)
        try db.create(table: "endurance_score_samples", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("timestamp", .text).notNull()
            t.column("enduranceScore", .integer)
            t.column("level", .integer)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // functional_metrics_samples (Q8)
        try db.create(table: "functional_metrics_samples", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("timestamp", .text).notNull()
            t.column("cyclingLactateThresholdHr", .integer)
            t.column("functionalThresholdPower", .integer)
            t.column("runningLactateThresholdHr", .integer)
            t.column("runningThresholdPower", .integer)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // training_status_samples (Q8)
        try db.create(table: "training_status_samples", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("timestamp", .text).notNull()
            t.column("status", .integer)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // dive_readiness_samples (Q8)
        try db.create(table: "dive_readiness_samples", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("timestamp", .text).notNull()
            t.column("diveReadiness", .integer)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // estimated_sleep_sessions (Q8)
        try db.create(table: "estimated_sleep_sessions", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("onset", .text).notNull()
            t.column("end", .text).notNull()
            t.column("inProgress", .integer).notNull()
            t.column("sleepMinutes", .integer).notNull()
            t.column("awakeMinutes", .integer).notNull()
            t.column("unknownMinutes", .integer).notNull()
            t.column("deepThreshold", .real).notNull()
            t.column("remThreshold", .real).notNull()
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // estimated_sleep_stage_spans (Q8): owned child of a session — the
        // deliberate exception to the SET NULL convention (D3 covers
        // device/workout relationships only).
        try db.create(table: "estimated_sleep_stage_spans", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("sessionID", .text).notNull().references("estimated_sleep_sessions", onDelete: .cascade)
            t.column("startDate", .text).notNull()
            t.column("endDate", .text).notNull()
            t.column("stage", .integer).notNull()
        }
        // sleep_restless_moments (Q8)
        try db.create(table: "sleep_restless_moments", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("timestamp", .text).notNull()
            t.column("restlessMomentsCount", .integer)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }
        // raw_sleep_minutes (Q8)
        try db.create(table: "raw_sleep_minutes", options: [.strict, .ifNotExists]) { t in
            t.primaryKey("id", .text)
            t.column("time", .text).notNull()
            t.column("kind", .integer).notNull()
            t.column("movement", .real).notNull()
            t.column("heartRate", .real)
            t.column("deviceID", .text).references("devices", onDelete: .setNull)
        }

        // Indexes: every read and every sync-time dedup check filters by
        // device (and a time window), so each sample/entry table gets a
        // secondary index on its device foreign key plus its time column;
        // `workout_laps` is looked up per workout, not per device, and
        // `estimated_sleep_stage_spans` per session. `goal_entries`,
        // `user_profile_entries`, `hr_zone_configs`, and the single-row
        // `device_registration` have no secondary indexes. Non-unique: the
        // indexes only speed up lookups, they add no constraint.
        try db.create(
            index: "idx_activity_samples_device_id_timestamp",
            on: "activity_samples", columns: ["deviceID", "timestamp"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_stress_samples_device_id_timestamp",
            on: "stress_samples", columns: ["deviceID", "timestamp"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_hrv_samples_device_id_timestamp",
            on: "hrv_samples", columns: ["deviceID", "timestamp"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_body_battery_samples_device_id_timestamp",
            on: "body_battery_samples", columns: ["deviceID", "timestamp"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_spo2_samples_device_id_timestamp",
            on: "spo2_samples", columns: ["deviceID", "timestamp"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_respiration_rate_samples_device_id_timestamp",
            on: "respiration_rate_samples", columns: ["deviceID", "timestamp"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_battery_samples_device_id_timestamp",
            on: "battery_samples", columns: ["deviceID", "timestamp"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_activity_records_device_id_timestamp",
            on: "activity_records", columns: ["deviceID", "timestamp"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_workout_time_in_zones_device_id_timestamp",
            on: "workout_time_in_zones", columns: ["deviceID", "timestamp"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_resting_heart_rate_entries_device_id_date",
            on: "resting_heart_rate_entries", columns: ["deviceID", "date"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_resting_metabolic_rate_entries_device_id_date",
            on: "resting_metabolic_rate_entries", columns: ["deviceID", "date"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_hrv_summary_entries_device_id_date",
            on: "hrv_summary_entries", columns: ["deviceID", "date"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_weight_entries_device_id_date",
            on: "weight_entries", columns: ["deviceID", "date"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_blood_pressure_entries_device_id_date",
            on: "blood_pressure_entries", columns: ["deviceID", "date"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_sleep_assessment_entries_device_id_date",
            on: "sleep_assessment_entries", columns: ["deviceID", "date"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_sleep_disruption_entries_device_id_date",
            on: "sleep_disruption_entries", columns: ["deviceID", "date"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_pai_scores_device_id_date",
            on: "pai_scores", columns: ["deviceID", "date"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_sleep_sessions_device_id_start_date",
            on: "sleep_sessions", columns: ["deviceID", "startDate"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_sleep_stage_events_device_id_start_date",
            on: "sleep_stage_events", columns: ["deviceID", "startDate"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_workouts_device_id_start_date",
            on: "workouts", columns: ["deviceID", "startDate"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_workout_laps_workout_id",
            on: "workout_laps", columns: ["workoutID"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_vo2_max_samples_device_id_timestamp",
            on: "vo2_max_samples", columns: ["deviceID", "timestamp"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_hill_score_samples_device_id_timestamp",
            on: "hill_score_samples", columns: ["deviceID", "timestamp"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_training_readiness_samples_device_id_timestamp",
            on: "training_readiness_samples", columns: ["deviceID", "timestamp"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_recovery_time_samples_device_id_timestamp",
            on: "recovery_time_samples", columns: ["deviceID", "timestamp"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_endurance_score_samples_device_id_timestamp",
            on: "endurance_score_samples", columns: ["deviceID", "timestamp"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_functional_metrics_samples_device_id_timestamp",
            on: "functional_metrics_samples", columns: ["deviceID", "timestamp"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_training_status_samples_device_id_timestamp",
            on: "training_status_samples", columns: ["deviceID", "timestamp"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_dive_readiness_samples_device_id_timestamp",
            on: "dive_readiness_samples", columns: ["deviceID", "timestamp"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_estimated_sleep_sessions_device_id_onset",
            on: "estimated_sleep_sessions", columns: ["deviceID", "onset"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_estimated_sleep_stage_spans_session_id",
            on: "estimated_sleep_stage_spans", columns: ["sessionID"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_sleep_restless_moments_device_id_timestamp",
            on: "sleep_restless_moments", columns: ["deviceID", "timestamp"], options: [.ifNotExists]
        )
        try db.create(
            index: "idx_raw_sleep_minutes_device_id_time",
            on: "raw_sleep_minutes", columns: ["deviceID", "time"], options: [.ifNotExists]
        )
    }
}
