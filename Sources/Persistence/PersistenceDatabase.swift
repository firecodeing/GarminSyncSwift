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
        try migrator.migrate(queue)
        return queue
    }
}
