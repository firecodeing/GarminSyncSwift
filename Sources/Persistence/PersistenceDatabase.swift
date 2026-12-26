import Foundation
import SQLiteData

/// Factory for the SQLiteData database queue that backs the `Persistence`
/// store.
///
/// The store is local-only (D1): the queue wraps a SQLite file, or an
/// in-memory database when no path is given (tests). The schema is created
/// with plain SQL statements — table definition SQL is frozen in time, so
/// constraints such as the UNIQUE `devices.deviceId` (D3) and the foreign
/// keys with ON DELETE SET NULL live here, next to the `@Table` structs they
/// constrain.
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
        var migrator = DatabaseMigrator()
        migrator.registerMigration("Create tables") { db in
            try #sql(
                """
                CREATE TABLE "devices" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "deviceId" TEXT NOT NULL UNIQUE,
                  "name" TEXT NOT NULL,
                  "productName" TEXT,
                  "firmwareVersion" TEXT,
                  "lastSyncDate" TEXT,
                  "batteryLevel" INTEGER
                ) STRICT
                """
            )
            .execute(db)
            try #sql(
                """
                CREATE TABLE "pai_scores" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "date" TEXT NOT NULL UNIQUE,
                  "value" REAL NOT NULL,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
            try #sql(
                """
                CREATE TABLE "activity_samples" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "timestamp" TEXT NOT NULL,
                  "heartRate" INTEGER,
                  "calories" REAL,
                  "activeCalories" INTEGER,
                  "steps" INTEGER,
                  "distance" REAL,
                  "activeTime" REAL,
                  "cycles" REAL,
                  "ascent" REAL,
                  "descent" REAL,
                  "moderateActivityMinutes" INTEGER,
                  "vigorousActivityMinutes" INTEGER,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
            try #sql(
                """
                CREATE TABLE "workouts" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "title" TEXT NOT NULL,
                  "sport" TEXT,
                  "startDate" TEXT NOT NULL,
                  "endDate" TEXT,
                  "distance" REAL,
                  "duration" REAL,
                  "averageHeartRate" INTEGER,
                  "maxHeartRate" INTEGER,
                  "calories" INTEGER,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
            try #sql(
                """
                CREATE TABLE "workout_laps" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "startTime" TEXT,
                  "duration" REAL,
                  "distance" REAL,
                  "averageHeartRate" INTEGER,
                  "maxHeartRate" INTEGER,
                  "workoutID" TEXT REFERENCES "workouts"("id") ON DELETE SET NULL,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
            try #sql(
                """
                CREATE TABLE "activity_records" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "timestamp" TEXT NOT NULL,
                  "heartRate" INTEGER,
                  "cadence" INTEGER,
                  "distance" REAL,
                  "speed" REAL,
                  "power" INTEGER,
                  "altitude" REAL,
                  "temperature" INTEGER,
                  "latitude" REAL,
                  "longitude" REAL,
                  "workoutID" TEXT REFERENCES "workouts"("id") ON DELETE SET NULL,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
            try #sql(
                """
                CREATE TABLE "sleep_sessions" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "startDate" TEXT NOT NULL,
                  "endDate" TEXT,
                  "deepDuration" REAL NOT NULL,
                  "lightDuration" REAL NOT NULL,
                  "remDuration" REAL NOT NULL,
                  "awakeDuration" REAL NOT NULL,
                  "overallScore" INTEGER,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
            try #sql(
                """
                CREATE TABLE "sleep_stage_events" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "startDate" TEXT NOT NULL,
                  "endDate" TEXT NOT NULL,
                  "stage" TEXT NOT NULL,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
            try #sql(
                """
                CREATE TABLE "stress_samples" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "timestamp" TEXT NOT NULL,
                  "value" INTEGER,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
            try #sql(
                """
                CREATE TABLE "body_battery_samples" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "timestamp" TEXT NOT NULL,
                  "level" INTEGER,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
            try #sql(
                """
                CREATE TABLE "spo2_samples" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "timestamp" TEXT NOT NULL,
                  "reading" INTEGER,
                  "confidence" INTEGER,
                  "mode" TEXT,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
            try #sql(
                """
                CREATE TABLE "respiration_rate_samples" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "timestamp" TEXT NOT NULL,
                  "rate" REAL,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
            try #sql(
                """
                CREATE TABLE "hrv_samples" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "timestamp" TEXT NOT NULL,
                  "value" REAL,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
            try #sql(
                """
                CREATE TABLE "resting_heart_rate_entries" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "date" TEXT NOT NULL,
                  "restingHeartRate" INTEGER,
                  "currentDayRestingHeartRate" INTEGER,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
            try #sql(
                """
                CREATE TABLE "resting_metabolic_rate_entries" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "date" TEXT NOT NULL,
                  "restingMetabolicRate" INTEGER,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
            try #sql(
                """
                CREATE TABLE "sleep_assessment_entries" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "date" TEXT NOT NULL,
                  "overallScore" INTEGER,
                  "deepScore" INTEGER,
                  "lightScore" INTEGER,
                  "remScore" INTEGER,
                  "awakeScore" INTEGER,
                  "durationScore" INTEGER,
                  "qualityScore" INTEGER,
                  "recoveryScore" INTEGER,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
            try #sql(
                """
                CREATE TABLE "nap_entries" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "startDate" TEXT NOT NULL,
                  "endDate" TEXT,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
            try #sql(
                """
                CREATE TABLE "sleep_disruption_entries" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "date" TEXT NOT NULL,
                  "severity" INTEGER,
                  "overnight" INTEGER NOT NULL,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
            try #sql(
                """
                CREATE TABLE "hrv_summary_entries" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "date" TEXT NOT NULL,
                  "weeklyAverage" REAL,
                  "lastNightAverage" REAL,
                  "baselineLowUpper" REAL,
                  "baselineBalancedLower" REAL,
                  "baselineBalancedUpper" REAL,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
            try #sql(
                """
                CREATE TABLE "weight_entries" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "date" TEXT NOT NULL,
                  "weight" REAL,
                  "percentFat" REAL,
                  "bmi" REAL,
                  "muscleMass" REAL,
                  "boneMass" REAL,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
            try #sql(
                """
                CREATE TABLE "blood_pressure_entries" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "date" TEXT NOT NULL,
                  "systolic" INTEGER,
                  "diastolic" INTEGER,
                  "meanArterialPressure" INTEGER,
                  "heartRate" INTEGER,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
        }
        migrator.registerMigration("Enrich data model") { db in
            // Workout summary fields the activity parser extracts from the
            // FIT session message: pace/power/elevation context for the
            // workout detail.
            try #sql("ALTER TABLE \"workouts\" ADD COLUMN \"subSport\" TEXT").execute(db)
            try #sql("ALTER TABLE \"workouts\" ADD COLUMN \"averageSpeed\" REAL").execute(db)
            try #sql("ALTER TABLE \"workouts\" ADD COLUMN \"maxSpeed\" REAL").execute(db)
            try #sql("ALTER TABLE \"workouts\" ADD COLUMN \"averagePower\" INTEGER").execute(db)
            try #sql("ALTER TABLE \"workouts\" ADD COLUMN \"maxPower\" INTEGER").execute(db)
            try #sql("ALTER TABLE \"workouts\" ADD COLUMN \"normalizedPower\" INTEGER").execute(db)
            try #sql("ALTER TABLE \"workouts\" ADD COLUMN \"averageCadence\" INTEGER").execute(db)
            try #sql("ALTER TABLE \"workouts\" ADD COLUMN \"totalAscent\" INTEGER").execute(db)
            try #sql("ALTER TABLE \"workouts\" ADD COLUMN \"totalDescent\" INTEGER").execute(db)
            try #sql("ALTER TABLE \"workouts\" ADD COLUMN \"totalTrainingEffect\" REAL").execute(db)
            try #sql("ALTER TABLE \"workouts\" ADD COLUMN \"trainingStressScore\" REAL").execute(db)
            try #sql("ALTER TABLE \"workouts\" ADD COLUMN \"intensityFactor\" REAL").execute(db)
            try #sql(
                """
                CREATE TABLE "workout_time_in_zones" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "timestamp" TEXT,
                  "zone1" REAL,
                  "zone2" REAL,
                  "zone3" REAL,
                  "zone4" REAL,
                  "zone5" REAL,
                  "workoutID" TEXT REFERENCES "workouts"("id") ON DELETE SET NULL,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
            // The goals the user configured in Garmin Connect, synced by the
            // watch in the GOALS file: the dashboard's goal gauge renders
            // against the real step goal.
            try #sql(
                """
                CREATE TABLE "goal_entries" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "type" INTEGER NOT NULL,
                  "value" REAL,
                  "targetValue" REAL,
                  "recurrence" INTEGER,
                  "enabled" INTEGER,
                  "startDate" TEXT,
                  "endDate" TEXT,
                  "sport" TEXT,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
            // The user profile from the SETTINGS file: heart-rate limits and
            // physical characteristics.
            try #sql(
                """
                CREATE TABLE "user_profile_entries" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "date" TEXT,
                  "gender" TEXT,
                  "age" INTEGER,
                  "height" REAL,
                  "weight" REAL,
                  "restingHeartRate" INTEGER,
                  "maxHeartRate" INTEGER,
                  "maxRunningHeartRate" INTEGER,
                  "maxBikingHeartRate" INTEGER,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
            // Battery levels parsed from the monitoring files: the watch
            // battery's history.
            try #sql(
                """
                CREATE TABLE "battery_samples" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "timestamp" TEXT NOT NULL,
                  "level" INTEGER,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
        }
        // Its own migration: "Enrich data model" may already be applied on
        // an existing store, and a migration that ran never re-runs — a new
        // table must live in a new migration so every store gets it.
        migrator.registerMigration("Add heart-rate zone configs") { db in
            // The watch's heart-rate zone configuration from the activity
            // files: the max HR behind the zone calculation and the
            // per-zone high boundaries, for the real zone boundaries of
            // the heart-rate charts.
            try #sql(
                """
                CREATE TABLE "hr_zone_configs" (
                  "id" TEXT NOT NULL PRIMARY KEY,
                  "maxHeartRate" INTEGER,
                  "thresholdHeartRate" INTEGER,
                  "boundary1" INTEGER,
                  "boundary2" INTEGER,
                  "boundary3" INTEGER,
                  "boundary4" INTEGER,
                  "boundary5" INTEGER,
                  "deviceID" TEXT REFERENCES "devices"("id") ON DELETE SET NULL
                ) STRICT
                """
            )
            .execute(db)
        }
        // Its own migration: a migration that already ran never re-runs, so
        // the indexes live here instead of being appended to the table
        // migrations above. Every read and every sync-time dedup check
        // filters by device (and a time window), so each sample/entry table
        // gets a secondary index on its device foreign key plus its time
        // column; `workout_laps` is looked up per workout, not per device.
        // Non-unique: the indexes only speed up lookups, they add no
        // constraint.
        migrator.registerMigration("Add device indexes") { db in
            try #sql(
                """
                CREATE INDEX "idx_activity_samples_device_id_timestamp"
                ON "activity_samples" ("deviceID", "timestamp")
                """
            ).execute(db)
            try #sql(
                """
                CREATE INDEX "idx_stress_samples_device_id_timestamp"
                ON "stress_samples" ("deviceID", "timestamp")
                """
            ).execute(db)
            try #sql(
                """
                CREATE INDEX "idx_hrv_samples_device_id_timestamp"
                ON "hrv_samples" ("deviceID", "timestamp")
                """
            ).execute(db)
            try #sql(
                """
                CREATE INDEX "idx_body_battery_samples_device_id_timestamp"
                ON "body_battery_samples" ("deviceID", "timestamp")
                """
            ).execute(db)
            try #sql(
                """
                CREATE INDEX "idx_spo2_samples_device_id_timestamp"
                ON "spo2_samples" ("deviceID", "timestamp")
                """
            ).execute(db)
            try #sql(
                """
                CREATE INDEX "idx_respiration_rate_samples_device_id_timestamp"
                ON "respiration_rate_samples" ("deviceID", "timestamp")
                """
            ).execute(db)
            try #sql(
                """
                CREATE INDEX "idx_battery_samples_device_id_timestamp"
                ON "battery_samples" ("deviceID", "timestamp")
                """
            ).execute(db)
            try #sql(
                """
                CREATE INDEX "idx_activity_records_device_id_timestamp"
                ON "activity_records" ("deviceID", "timestamp")
                """
            ).execute(db)
            try #sql(
                """
                CREATE INDEX "idx_workout_time_in_zones_device_id_timestamp"
                ON "workout_time_in_zones" ("deviceID", "timestamp")
                """
            ).execute(db)
            try #sql(
                """
                CREATE INDEX "idx_resting_heart_rate_entries_device_id_date"
                ON "resting_heart_rate_entries" ("deviceID", "date")
                """
            ).execute(db)
            try #sql(
                """
                CREATE INDEX "idx_resting_metabolic_rate_entries_device_id_date"
                ON "resting_metabolic_rate_entries" ("deviceID", "date")
                """
            ).execute(db)
            try #sql(
                """
                CREATE INDEX "idx_hrv_summary_entries_device_id_date"
                ON "hrv_summary_entries" ("deviceID", "date")
                """
            ).execute(db)
            try #sql(
                """
                CREATE INDEX "idx_weight_entries_device_id_date"
                ON "weight_entries" ("deviceID", "date")
                """
            ).execute(db)
            try #sql(
                """
                CREATE INDEX "idx_blood_pressure_entries_device_id_date"
                ON "blood_pressure_entries" ("deviceID", "date")
                """
            ).execute(db)
            try #sql(
                """
                CREATE INDEX "idx_sleep_assessment_entries_device_id_date"
                ON "sleep_assessment_entries" ("deviceID", "date")
                """
            ).execute(db)
            try #sql(
                """
                CREATE INDEX "idx_sleep_disruption_entries_device_id_date"
                ON "sleep_disruption_entries" ("deviceID", "date")
                """
            ).execute(db)
            try #sql(
                """
                CREATE INDEX "idx_pai_scores_device_id_date"
                ON "pai_scores" ("deviceID", "date")
                """
            ).execute(db)
            try #sql(
                """
                CREATE INDEX "idx_sleep_sessions_device_id_start_date"
                ON "sleep_sessions" ("deviceID", "startDate")
                """
            ).execute(db)
            try #sql(
                """
                CREATE INDEX "idx_sleep_stage_events_device_id_start_date"
                ON "sleep_stage_events" ("deviceID", "startDate")
                """
            ).execute(db)
            try #sql(
                """
                CREATE INDEX "idx_nap_entries_device_id_start_date"
                ON "nap_entries" ("deviceID", "startDate")
                """
            ).execute(db)
            try #sql(
                """
                CREATE INDEX "idx_workouts_device_id_start_date"
                ON "workouts" ("deviceID", "startDate")
                """
            ).execute(db)
            try #sql(
                """
                CREATE INDEX "idx_workout_laps_workout_id"
                ON "workout_laps" ("workoutID")
                """
            ).execute(db)
        }
        try migrator.migrate(queue)
        return queue
    }
}
