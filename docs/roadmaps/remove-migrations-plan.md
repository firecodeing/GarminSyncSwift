# Plan

*Revised against base commit c839489 (main): the FIT model files moved from
`Sources/GarminCore/Fit/` to the new `GarminEntities` SPM target; paths below
reflect the new structure.*

## Goal

Three parts, all in this one change:

1. Remove the `DatabaseMigrator` pattern from `PersistenceDatabase.swift` entirely and
   define the complete data structure directly in `makeQueue(path:)` using GRDB's
   Swift DDL API (`db.create(table:options:body:)` and
   `db.create(index:on:columns:options:condition:)`), with all four current migrations
   folded into one final schema definition.
2. Apply the confirmed data model changes from the interview: two enum conversions,
   end-to-end nap removal, the battery model rename, and five fields tightened to
   required.
3. Relocate the Persistence module from the Swift package (`Sources/Persistence/`,
   SPM target `Persistence`) into the Xcode app project as a framework target
   (`App/Persistence/`), declared in `App/project.yml` alongside Domain, Data, and
   Presentation, with `Package.swift` and all target dependencies updated.
4. Move the sqlite-data dependency from `Package.swift` to the Xcode app project:
   `App/project.yml` already declares the sqlite-data package (url, version 1.13.0)
   and every app target references its `SQLiteData` product, so `Package.swift`
   drops the sqlite-data package dependency and the Xcode project becomes the
   single source of truth for SQLiteData/GRDB (M2).

The `@Table` structs stay the type-safe query/mapping layer; the schema DDL lives in
`PersistenceDatabase.swift` because the `@Table` macros cannot express constraints
(verified — see Confirmed decisions).

## Confirmed decisions (interview, this task)

| ID | Decision |
| --- | --- |
| Q1 | No existing database file: the user uninstalled the app, so no `persistence.sqlite` exists in the wild. Fresh-install approach — no data migration, no schema version check. |
| Q2/Q4 | Schema DDL is written with GRDB's Swift DDL API (`create(table:)` with `.unique()`, `.references(_:onDelete:)`, `create(index:on:columns:options:)`) instead of raw SQL strings. The `@Table` macros remain the query/mapping layer only. |
| N1 | Schema creation is idempotent: every table and index is created with the `.ifNotExists` option, because the app and the widget extension share the same `persistence.sqlite` file and both call `makeQueue(path:)`. |
| Q5 | Nap handling is removed end-to-end: GarminCore FIT parsing (`FitNap.swift`, `FitSleepData.naps`, `FitSleepParser` nap handling, `FitNap` test fixture), the persistence layer (`NapEntry.swift`, `nap_entries` table + index), the service code, the debug delete, and all tests. |
| Q6 | Both battery tables stay — `BatterySampleEntry` (watch battery charge %) and `BodyBatterySample` (Body Battery energy) measure different metrics from different FIT messages. `BatterySampleEntry` is renamed `DeviceBatterySampleEntry` for clarity; the table name `battery_samples` is unchanged. |
| DM1 | `SleepStageEvent.stage` becomes a String-raw enum with cases `awake`, `light`, `deep`, `rem` (mirrors GarminCore `SleepStage`); column stays TEXT. |
| DM2 | `GoalEntry.type` becomes an Int-raw enum with cases `time=0`, `distance=1`, `calories=2`, `frequency=3`, `steps=4`, `ascent=5`, `activeMinutes=6` (mirrors the seven valid FITSwiftSDK `Goal` cases); column stays INTEGER. `invalid=0xFF` never reaches persistence (the SDK getter returns nil and the persist loop skips nil types). `recurrence` stays `Int?` (out of scope) and keeps its raw-value constant. |
| DM3 | `DeviceBatterySampleEntry.level` (ex-`BatterySampleEntry.level`), `HrvSample.value`, `RespirationRateSample.rate`, `RestingMetabolicRateEntry.restingMetabolicRate`, and `StressSample.value` become required: non-optional Swift property + NOT NULL column + persist-loop guard that skips samples whose FIT value is missing. |
| DM4 | `RestingHeartRateEntry` enforces at least one of `restingHeartRate`/`currentDayRestingHeartRate` non-null: both properties stay individually optional, enforced by a persist-loop guard (skip when both nil) plus a SQL CHECK constraint as backstop. |
| Q7 | `DeviceRegistrationStore` moves off UserDefaults into the Persistence framework: its state (`hasRegisteredDevice`, `lastConnectedDeviceId`) lives in a new single-row `device_registration` table in the SQLite schema; the store reads/writes through the database queue while keeping its sync Domain-protocol API via the in-memory `StreamState` cache. All other storage mechanisms stay where they are (export directory store, sync download staging, debug logging, SnapshotCache — none are persisted app-data storage). |
| Q8 | "Persist all FIT file data": typed tables (Option C) for every newly parsed sample type — 8 GB metric sample tables from `FitMonitoringData` plus `estimated_sleep_sessions` (+ `estimated_sleep_stage_spans` child table), `sleep_restless_moments`, and `raw_sleep_minutes` from `FitSleepData`. Schema becomes 38 tables / 33 indexes. The user confirmed no backward compatibility is needed: all schema changes apply to the fresh definition only. |
| M1 | Persistence moves out of the Swift package into the Xcode app project as a framework target named `Persistence`, declared in `App/project.yml` with sources at `App/Persistence/`; `Package.swift` drops the Persistence product/target and the PersistenceTests SPM test target; all dependent targets rewire from the GarminSync package product to the Persistence target. The module name stays `Persistence`, so every `import Persistence` statement is textually unchanged. |
| M2 | The sqlite-data dependency moves from `Package.swift` to the Xcode app project: `App/project.yml` already declares the sqlite-data package (url, version 1.13.0) and every app target references its `SQLiteData` product, so `Package.swift` drops the sqlite-data package dependency. Verified: no remaining SPM target (GarminCore, GarminEntities, GarminProtobuf) imports SQLiteData or GRDB, so the SPM package no longer needs it. The Xcode project becomes the single source of truth for SQLiteData/GRDB. |

## Verified API facts (pinned dependencies)

Verified against the exact pinned sources; the builder uses them directly:

| Need | API |
| --- | --- |
| Create table, STRICT + idempotent | `try db.create(table: "name", options: [.strict, .ifNotExists]) { t in ... }` (GRDB 7.12.1, ba709ef3c — `TableOptions.strict`, `TableOptions.ifNotExists`) |
| `id TEXT NOT NULL PRIMARY KEY` | `t.primaryKey("id", .text)` — GRDB adds `NOT NULL` automatically for non-integer primary keys |
| Column `NOT NULL` | `t.column("name", .text).notNull()` |
| Column `UNIQUE` | `t.column("deviceId", .text).unique()` |
| FK with exact column name + ON DELETE SET NULL | `t.column("deviceID", .text).references("devices", onDelete: .setNull)` (`ColumnDefinition.references(_:column:onDelete:onUpdate:deferred:)`). Do **not** use `belongsTo`, which derives column names like `deviceId` instead of the schema's `deviceID`/`workoutID` |
| CHECK constraint | `t.check(sql: "restingHeartRate IS NOT NULL OR currentDayRestingHeartRate IS NOT NULL")` (GRDB `TableDefinition.check`) |
| Column types | `.text` → `TEXT`, `.integer` → `INTEGER`, `.real` → `REAL`. Use `.real` for every floating-point column — `.double` emits `DOUBLE`, which SQLite STRICT tables reject |
| Indexes with exact names, idempotent | `try db.create(index: "idx_...", on: "table", columns: ["deviceID", "timestamp"], options: [.ifNotExists])` (`IndexOptions.ifNotExists`) |
| Enum columns | The pinned swift-structured-queries 0.39.2 (72d536d5) supports `RawRepresentable` enum columns with String/Int raw values (see its "Defining your schema > Enum tables" and `QueryRepresentable` docs); builder verifies round-trip in tests |
| XcodeGen `embed: true` | Already used in `App/project.yml` for the widget's Domain/Presentation dependencies — app extensions must embed layer frameworks or dyld fails with "library not loaded" |

The `@Table`/`@Column` macros support only table name, column rename `as`, `primaryKey`,
`generated`, `lazyInitializable`, and `schema` — no syntax for UNIQUE, FOREIGN
KEY/ON DELETE, indexes, or STRICT tables, and no tools to construct `CREATE TABLE`.
This is why the constraints stay in the GRDB DDL rather than moving into the macros.

## Design

### Schema creation (`makeQueue` / `createSchema`)

`PersistenceDatabase.makeQueue(path:)` keeps its exact signature
(`public static func makeQueue(path: String? = nil) throws -> DatabaseQueue`) and its
queue configuration:

1. File-backed queues (`path` non-nil): `Configuration` with `journalMode = .wal` and
   `busyMode = .timeout(5)` (A5 — the widget extension reads from a separate process
   during app writes).
2. In-memory queues (`path` nil, tests): `DatabaseQueue(named: nil)` with GRDB defaults.
3. After the queue is created, run the schema definition once inside a single write
   transaction: `try queue.write { db in try Self.createSchema(in: db) }`. A private
   `static func createSchema(in db: Database) throws` holds all 38 table definitions
   and all 33 index creations. Every statement uses `.ifNotExists`, so re-running
   `makeQueue(path:)` on an already-initialized file (the widget process opening the
   shared store after the app) is a no-op instead of an error. The write transaction
   serializes concurrent schema creation between the two processes under SQLite
   locking with the busy timeout.

The `DatabaseMigrator`, all four `registerMigration` blocks, and the
`migrator.migrate(queue)` call are deleted. Doc comments that describe the
migration-based schema creation are rewritten. No caller of `makeQueue` changes
(`App/Data/Sync/SyncPersistenceService.swift`, `App/GarminSyncIosWidget/SharedStore.swift`,
tests).

### Module relocation (M1, M2): Persistence SPM package → Xcode framework target; sqlite-data → Xcode project

Target structure after the move (fits the existing layer architecture — Persistence
stays a leaf infrastructure module depending only on SQLiteData, exactly as its SPM
target does today):

| Target | Type | Sources | Dependencies |
| --- | --- | --- | --- |
| Domain | framework | `App/Domain` | none |
| Persistence | framework (new) | `App/Persistence` | sqlite-data `SQLiteData` package product |
| Data | framework | `App/Data` | Domain (target), Persistence (target), GarminCore + GarminProtobuf + **GarminEntities** (GarminSync package), SQLiteData |
| Presentation | framework | `App/Presentation` | Domain (target) only |
| GarminSyncIos | application | `App/GarminSyncIos` | Domain, Data, Presentation, GarminSyncIosWidget (unchanged — it does not import Persistence) |
| GarminSyncIosWidget | app-extension | `App/GarminSyncIosWidget` | Domain (embed), Presentation (embed), Persistence (**embed: true**), SQLiteData |
| GarminSyncIosTests | unit-test | `App/GarminSyncIosTests` | GarminSyncIos (TEST_HOST), Domain, Data, Presentation, Persistence (target), GarminCore, GarminProtobuf, **GarminEntities**, SQLiteData |
| GarminSyncIosWidgetTests | unit-test | `App/GarminSyncIosWidgetTests` + widget sources | GarminSyncIos (TEST_HOST), Domain, Data, Presentation, Persistence (target), SQLiteData |
| PersistenceTests | unit-test (new) | `App/PersistenceTests` | Persistence (target), SQLiteData; registered in the GarminSyncIos scheme's test targets |

Directory moves:

1. `git mv Sources/Persistence App/Persistence` (all 27 model files + `PersistenceDatabase.swift`).
2. `git mv Tests/PersistenceTests App/PersistenceTests` (`PersistenceModelTests.swift`).
3. `Tests/` then contains only `GarminCoreTests`, which stays in the SPM package.

`Package.swift` changes:

1. Remove the `.library(name: "Persistence")` product.
2. Remove the `.target(name: "Persistence")` declaration.
3. Remove the `.testTarget(name: "PersistenceTests")` declaration.
4. Keep the GarminCore, GarminProtobuf, and **GarminEntities** products/targets and
   the GarminCoreTests test target unchanged (GarminEntities is a new dependency-free
   SPM target that GarminCore depends on).
5. **Remove the sqlite-data package dependency** (M2): delete the
   `.package(url: "https://github.com/pointfreeco/sqlite-data", from: "1.9.0")`
   entry. No remaining SPM target imports SQLiteData or GRDB (verified), so the
   SPM package no longer needs it; sqlite-data is declared only in
   `App/project.yml` (version 1.13.0, matching the version the code was built
   against). GRDB arrives transitively through the Xcode project's sqlite-data
   declaration.
6. Run `swift package resolve` to refresh `Package.resolved` (sqlite-data and GRDB
   pins drop out of the SPM resolution).

`App/project.yml` changes:

1. Add a `Persistence` framework target: `type: framework`, `platform: iOS`,
   `sources: path: Persistence`, dependency `- package: sqlite-data product: SQLiteData`,
   and settings mirroring Domain/Data (`SWIFT_VERSION: 6.0`,
   `GENERATE_INFOPLIST_FILE: YES`, Debug `ENABLE_TESTABILITY: YES` +
   `SWIFT_ACTIVE_COMPILATION_CONDITIONS: DEBUG` — the latter two are required for
   `@testable import Persistence` in the relocated `PersistenceModelTests.swift`).
2. `Data` target: replace `- package: GarminSync product: Persistence` with
   `- target: Persistence`.
3. `GarminSyncIosWidget` target: replace the package product with
   `- target: Persistence` **and `embed: true`** — app extensions must embed layer
   frameworks or the widget fails at runtime with a dyld "library not loaded" error
   (the existing comment in `project.yml` documents exactly this for Domain and
   Presentation).
4. `GarminSyncIosWidgetTests` and `GarminSyncIosTests` targets: replace the package
   product with `- target: Persistence`.
5. Add a `PersistenceTests` unit-test target: `sources: path: PersistenceTests`,
   dependencies `- target: Persistence` and `- package: sqlite-data product: SQLiteData`,
   test-bundle settings (`GENERATE_INFOPLIST_FILE: YES`, Debug
   `SWIFT_ACTIVE_COMPILATION_CONDITIONS: DEBUG`); register it in the GarminSyncIos
   scheme's `testTargets` so it runs with the app scheme's tests. If the host-less
   test bundle shows linkage problems, host it in the app like the other test
   targets — the builder verifies by building and running it.
6. The `packages:` section: the local `GarminSync` package (path `..`)
   still provides the GarminCore, GarminProtobuf, and GarminEntities products, and
   sqlite-data is declared **only here in `App/project.yml`** (url, version 1.13.0) —
   it is the single source of truth for SQLiteData/GRDB after M2 removes it from
   `Package.swift`. Because `App/Data` and `App/GarminSyncIosTests` now
   import GarminEntities (SyncPersistenceService, FitFileImportService,
   GarminSyncPersistenceRepository, and three test files), both targets must also
   declare `- package: GarminSync product: GarminEntities` in `project.yml` — add
   this alongside the Persistence target rewiring above. The widget targets do not
   import GarminEntities and need no change for it.
7. Run `cd App && xcodegen` and verify clean regeneration plus builds of all targets.

Import statements: **unchanged.** The framework target keeps the module name
`Persistence`, so all 19 `import Persistence` / `@testable import Persistence` sites
(Data: 7 files; widget: 2; widget tests: 3; app tests: 5; relocated
`PersistenceModelTests.swift`: 1; plus `SyncPersistenceService` extensions) compile
textually as-is — only the dependency wiring changes.

## Final schema — 38 tables, 33 indexes

Column notation: `name TYPE` plus constraints; `PK` = `TEXT NOT NULL PRIMARY KEY`
via `t.primaryKey("id", .text)`; `FK(table)` = `REFERENCES table(id) ON DELETE SET NULL`
via `.references("table", onDelete: .setNull)` on the exact column name (`deviceID` or
`workoutID`). Every table is created STRICT (`options: [.strict, .ifNotExists]`).
Every `REAL` column uses GRDB `.real`, never `.double`. Changes from the previous
schema are marked **[DM]**:

| # | Table | Columns |
| --- | --- | --- |
| 1 | devices | id PK; deviceId TEXT NOT NULL UNIQUE; name TEXT NOT NULL; productName TEXT; firmwareVersion TEXT; lastSyncDate TEXT; batteryLevel INTEGER |
| 2 | pai_scores | id PK; date TEXT NOT NULL UNIQUE; value REAL NOT NULL; deviceID FK(devices) |
| 3 | activity_samples | id PK; timestamp TEXT NOT NULL; heartRate INTEGER; calories REAL; activeCalories INTEGER; steps INTEGER; distance REAL; activeTime REAL; cycles REAL; ascent REAL; descent REAL; moderateActivityMinutes INTEGER; vigorousActivityMinutes INTEGER; deviceID FK(devices) |
| 4 | workouts | id PK; title TEXT NOT NULL; sport TEXT; subSport TEXT; startDate TEXT NOT NULL; endDate TEXT; distance REAL; duration REAL; averageHeartRate INTEGER; maxHeartRate INTEGER; calories INTEGER; averageSpeed REAL; maxSpeed REAL; averagePower INTEGER; maxPower INTEGER; normalizedPower INTEGER; averageCadence INTEGER; totalAscent INTEGER; totalDescent INTEGER; totalTrainingEffect REAL; trainingStressScore REAL; intensityFactor REAL; deviceID FK(devices) |
| 5 | workout_laps | id PK; startTime TEXT; duration REAL; distance REAL; averageHeartRate INTEGER; maxHeartRate INTEGER; workoutID FK(workouts); deviceID FK(devices) |
| 6 | activity_records | id PK; timestamp TEXT NOT NULL; heartRate INTEGER; cadence INTEGER; distance REAL; speed REAL; power INTEGER; altitude REAL; temperature INTEGER; latitude REAL; longitude REAL; workoutID FK(workouts); deviceID FK(devices) |
| 7 | sleep_sessions | id PK; startDate TEXT NOT NULL; endDate TEXT; deepDuration REAL NOT NULL; lightDuration REAL NOT NULL; remDuration REAL NOT NULL; awakeDuration REAL NOT NULL; overallScore INTEGER; deviceID FK(devices) |
| 8 | sleep_stage_events | id PK; startDate TEXT NOT NULL; endDate TEXT NOT NULL; stage TEXT NOT NULL **[DM1: enum raw values awake/light/deep/rem]**; deviceID FK(devices) |
| 9 | stress_samples | id PK; timestamp TEXT NOT NULL; value INTEGER NOT NULL **[DM3]**; deviceID FK(devices) |
| 10 | body_battery_samples | id PK; timestamp TEXT NOT NULL; level INTEGER; deviceID FK(devices) |
| 11 | spo2_samples | id PK; timestamp TEXT NOT NULL; reading INTEGER; confidence INTEGER; mode TEXT; deviceID FK(devices) |
| 12 | respiration_rate_samples | id PK; timestamp TEXT NOT NULL; rate REAL NOT NULL **[DM3]**; deviceID FK(devices) |
| 13 | hrv_samples | id PK; timestamp TEXT NOT NULL; value REAL NOT NULL **[DM3]**; deviceID FK(devices) |
| 14 | resting_heart_rate_entries | id PK; date TEXT NOT NULL; restingHeartRate INTEGER; currentDayRestingHeartRate INTEGER; deviceID FK(devices); **CHECK (restingHeartRate IS NOT NULL OR currentDayRestingHeartRate IS NOT NULL) [DM4]** |
| 15 | resting_metabolic_rate_entries | id PK; date TEXT NOT NULL; restingMetabolicRate INTEGER NOT NULL **[DM3]**; deviceID FK(devices) |
| 16 | sleep_assessment_entries | id PK; date TEXT NOT NULL; overallScore INTEGER; deepScore INTEGER; lightScore INTEGER; remScore INTEGER; awakeScore INTEGER; durationScore INTEGER; qualityScore INTEGER; recoveryScore INTEGER; deviceID FK(devices) |
| 17 | ~~nap_entries~~ | **removed [Q5]** |
| 18 | sleep_disruption_entries | id PK; date TEXT NOT NULL; severity INTEGER; overnight INTEGER NOT NULL; deviceID FK(devices) |
| 19 | hrv_summary_entries | id PK; date TEXT NOT NULL; weeklyAverage REAL; lastNightAverage REAL; baselineLowUpper REAL; baselineBalancedLower REAL; baselineBalancedUpper REAL; deviceID FK(devices) |
| 20 | weight_entries | id PK; date TEXT NOT NULL; weight REAL; percentFat REAL; bmi REAL; muscleMass REAL; boneMass REAL; deviceID FK(devices) |
| 21 | blood_pressure_entries | id PK; date TEXT NOT NULL; systolic INTEGER; diastolic INTEGER; meanArterialPressure INTEGER; heartRate INTEGER; deviceID FK(devices) |
| 22 | workout_time_in_zones | id PK; timestamp TEXT; zone1 REAL; zone2 REAL; zone3 REAL; zone4 REAL; zone5 REAL; workoutID FK(workouts); deviceID FK(devices) |
| 23 | goal_entries | id PK; type INTEGER NOT NULL **[DM2: enum raw values 0-6]**; value REAL; targetValue REAL; recurrence INTEGER; enabled INTEGER; startDate TEXT; endDate TEXT; sport TEXT; deviceID FK(devices) |
| 24 | user_profile_entries | id PK; date TEXT; gender TEXT; age INTEGER; height REAL; weight REAL; restingHeartRate INTEGER; maxHeartRate INTEGER; maxRunningHeartRate INTEGER; maxBikingHeartRate INTEGER; deviceID FK(devices) |
| 25 | battery_samples | id PK; timestamp TEXT NOT NULL; level INTEGER NOT NULL **[DM3/Q6: DeviceBatterySampleEntry, table name unchanged]**; deviceID FK(devices) |
| 26 | hr_zone_configs | id PK; maxHeartRate INTEGER; thresholdHeartRate INTEGER; boundary1 INTEGER; boundary2 INTEGER; boundary3 INTEGER; boundary4 INTEGER; boundary5 INTEGER; deviceID FK(devices) |
| 27 | device_registration | id PK (single-row table, fixed sentinel id); hasRegisteredDevice INTEGER NOT NULL (Bool); lastConnectedDeviceId TEXT **[Q7: new — replaces the UserDefaults registration state]** |
| 28 | vo2_max_samples | id PK; timestamp TEXT NOT NULL; vo2Max REAL; category INTEGER **[Q8: enum raw values generic=0, cycling=1]**; deviceID FK(devices) |
| 29 | hill_score_samples | id PK; timestamp TEXT NOT NULL; hillEndurance INTEGER; hillScore INTEGER; hillStrength INTEGER; level INTEGER; deviceID FK(devices) |
| 30 | training_readiness_samples | id PK; timestamp TEXT NOT NULL; trainingReadiness INTEGER; level INTEGER; deviceID FK(devices) |
| 31 | recovery_time_samples | id PK; timestamp TEXT NOT NULL; recoveryMinutes INTEGER; deviceID FK(devices) |
| 32 | endurance_score_samples | id PK; timestamp TEXT NOT NULL; enduranceScore INTEGER; level INTEGER; deviceID FK(devices) |
| 33 | functional_metrics_samples | id PK; timestamp TEXT NOT NULL; cyclingLactateThresholdHr INTEGER; functionalThresholdPower INTEGER; runningLactateThresholdHr INTEGER; runningThresholdPower INTEGER; deviceID FK(devices) |
| 34 | training_status_samples | id PK; timestamp TEXT NOT NULL; status INTEGER **[Q8: enum raw values paused=-1, noStatus=0, detraining=1, unproductive=2, overreaching=3, maintaining=4, recovery=5, peaking=6, productive=7, strained=8]**; deviceID FK(devices) |
| 35 | dive_readiness_samples | id PK; timestamp TEXT NOT NULL; diveReadiness INTEGER; deviceID FK(devices) |
| 36 | estimated_sleep_sessions | id PK; onset TEXT NOT NULL; end TEXT NOT NULL; inProgress INTEGER NOT NULL (Bool); sleepMinutes INTEGER NOT NULL; awakeMinutes INTEGER NOT NULL; unknownMinutes INTEGER NOT NULL; deepThreshold REAL NOT NULL; remThreshold REAL NOT NULL; deviceID FK(devices) **[Q8]** |
| 37 | estimated_sleep_stage_spans | id PK; sessionID TEXT NOT NULL REFERENCES estimated_sleep_sessions(id) ON DELETE CASCADE **[Q8: owned child — deliberate exception to the SET NULL convention; D3 covers device/workout relationships only]**; startDate TEXT NOT NULL; endDate TEXT NOT NULL; stage INTEGER NOT NULL **[Q8: enum raw values awake=0, light=1, deep=2, rem=3, unknown=4]** |
| 38 | sleep_restless_moments | id PK; timestamp TEXT NOT NULL; restlessMomentsCount INTEGER; deviceID FK(devices) **[Q8]** |
| 39 | raw_sleep_minutes | id PK; time TEXT NOT NULL; kind INTEGER NOT NULL **[Q8: enum raw values raw=0, awake=1, unmeasurable=2]**; movement REAL NOT NULL; heartRate REAL; deviceID FK(devices) **[Q8]** |

Tables 1–21 and 24–27 are the previous schema with the data-model changes applied;
`nap_entries` (previous #17) is removed, `device_registration` (row 27) is added
[Q7], and rows 28–39 are the Q8 typed tables for all newly parsed FIT sample
types, leaving 38 tables.

## Indexes — 33 (previous 22 minus `idx_nap_entries_device_id_start_date` = 21, plus 12 Q8 indexes)

Every index is non-unique and created with `db.create(index:on:columns:options:)`
using `options: [.ifNotExists]`.

| Index | Table | Columns |
| --- | --- | --- |
| idx_activity_samples_device_id_timestamp | activity_samples | deviceID, timestamp |
| idx_stress_samples_device_id_timestamp | stress_samples | deviceID, timestamp |
| idx_hrv_samples_device_id_timestamp | hrv_samples | deviceID, timestamp |
| idx_body_battery_samples_device_id_timestamp | body_battery_samples | deviceID, timestamp |
| idx_spo2_samples_device_id_timestamp | spo2_samples | deviceID, timestamp |
| idx_respiration_rate_samples_device_id_timestamp | respiration_rate_samples | deviceID, timestamp |
| idx_battery_samples_device_id_timestamp | battery_samples | deviceID, timestamp |
| idx_activity_records_device_id_timestamp | activity_records | deviceID, timestamp |
| idx_workout_time_in_zones_device_id_timestamp | workout_time_in_zones | deviceID, timestamp |
| idx_resting_heart_rate_entries_device_id_date | resting_heart_rate_entries | deviceID, date |
| idx_resting_metabolic_rate_entries_device_id_date | resting_metabolic_rate_entries | deviceID, date |
| idx_hrv_summary_entries_device_id_date | hrv_summary_entries | deviceID, date |
| idx_weight_entries_device_id_date | weight_entries | deviceID, date |
| idx_blood_pressure_entries_device_id_date | blood_pressure_entries | deviceID, date |
| idx_sleep_assessment_entries_device_id_date | sleep_assessment_entries | deviceID, date |
| idx_sleep_disruption_entries_device_id_date | sleep_disruption_entries | deviceID, date |
| idx_pai_scores_device_id_date | pai_scores | deviceID, date |
| idx_sleep_sessions_device_id_start_date | sleep_sessions | deviceID, startDate |
| idx_sleep_stage_events_device_id_start_date | sleep_stage_events | deviceID, startDate |
| idx_workouts_device_id_start_date | workouts | deviceID, startDate |
| idx_workout_laps_workout_id | workout_laps | workoutID |
| idx_vo2_max_samples_device_id_timestamp | vo2_max_samples | deviceID, timestamp **[Q8]** |
| idx_hill_score_samples_device_id_timestamp | hill_score_samples | deviceID, timestamp **[Q8]** |
| idx_training_readiness_samples_device_id_timestamp | training_readiness_samples | deviceID, timestamp **[Q8]** |
| idx_recovery_time_samples_device_id_timestamp | recovery_time_samples | deviceID, timestamp **[Q8]** |
| idx_endurance_score_samples_device_id_timestamp | endurance_score_samples | deviceID, timestamp **[Q8]** |
| idx_functional_metrics_samples_device_id_timestamp | functional_metrics_samples | deviceID, timestamp **[Q8]** |
| idx_training_status_samples_device_id_timestamp | training_status_samples | deviceID, timestamp **[Q8]** |
| idx_dive_readiness_samples_device_id_timestamp | dive_readiness_samples | deviceID, timestamp **[Q8]** |
| idx_estimated_sleep_sessions_device_id_onset | estimated_sleep_sessions | deviceID, onset **[Q8]** |
| idx_estimated_sleep_stage_spans_session_id | estimated_sleep_stage_spans | sessionID **[Q8]** |
| idx_sleep_restless_moments_device_id_timestamp | sleep_restless_moments | deviceID, timestamp **[Q8]** |
| idx_raw_sleep_minutes_device_id_time | raw_sleep_minutes | deviceID, time **[Q8]** |

`goal_entries`, `user_profile_entries`, and `hr_zone_configs` have no secondary
indexes. `devices.deviceId` and `pai_scores.date` UNIQUE constraints imply their own
indexes. The 12 Q8 indexes follow the established pattern: every sample/entry
table gets a secondary index on its device foreign key plus its time column;
`estimated_sleep_stage_spans` is indexed by its session foreign key like
`workout_laps` is indexed by `workoutID`.

## Data model changes (details)

### Enum conversions (DM1, DM2)

`SleepStageEvent.stage` becomes a String-raw enum (e.g. nested `Stage`) with cases
`awake`, `light`, `deep`, `rem` — mirroring GarminCore `SleepStage`
(now at `Sources/GarminEntities/Sleep/FitSleepModels.swift`; cases unchanged). Column stays TEXT. The
service maps GarminCore `SleepStage` → the persistence enum at insert
(`App/Data/Sync/SyncPersistenceService.swift`); the My Day mapping maps the enum →
domain `String` via `rawValue` (`App/Data/Sync/SyncPersistenceService+MyDayStats.swift`,
whose `MyDayStatsSnapshot.SleepStageEvent.stage` stays `String`); the debug seed maps
its stage string to the enum case. Persistence does not depend on GarminCore, so
the enum is defined in the Persistence module.

`GoalEntry.type` becomes an Int-raw enum with cases `time=0`, `distance=1`,
`calories=2`, `frequency=3`, `steps=4`, `ascent=5`, `activeMinutes=6` — mirroring
the seven valid FITSwiftSDK `Goal` cases (`Goal.invalid = 0xFF` never persists:
the SDK getter returns nil and the persist loop already skips nil types). Column
stays INTEGER. The `stepsTypeRawValue`/`caloriesTypeRawValue` statics are replaced
by enum cases at the read sites (`App/Data/Sync/SyncPersistenceService+MyDayStats.swift`,
`App/GarminSyncIosWidget/SharedStoreHealthStatsRepository.swift`); the
`dailyRecurrenceRawValue` constant stays because `recurrence` is out of scope.

### Rename (Q6)

`BatterySampleEntry` → `DeviceBatterySampleEntry`: rename
`App/Persistence/Metrics/BatterySampleEntry.swift` →
`DeviceBatterySampleEntry.swift` and the type; the `@Table("battery_samples")`
name is unchanged (no SQL impact beyond the NOT NULL tightening). Update the two
reference sites: `App/Data/Sync/SyncPersistenceService.swift` (dedup keys + insert)
and `App/Data/Sync/SyncPersistenceService+BatteryHistory.swift`.

### Required fields (DM3) — pattern

Non-optional Swift property + `NOT NULL` column + persist-loop guard that skips
samples whose FIT value is missing. Verified parse-time state: stress value is
already guarded at parse (`handleStressLevel` only appends when
`getStressLevelValue()` is non-nil), as are resting metabolic rate
(`handleMonitoringInfo` guards nil), the resting heart rate pair
(`handleRestingHeartRate` already skips both-nil), and HRV value (non-nil in both
handlers; the service already guards). Battery `capacity` (`handleBattery` has no
nil guard) and respiration `rate` (`handleRespirationRate` passes the optional
through) are still unguarded at parse, so the service-side guard is required for
those two. Read sites drop the now-obsolete nil-checks: `BatteryHistory` (`guard
let level = entry.level` becomes direct use) and the My Day stress mapping
(`guard let value = $0.value` becomes direct use).

### RestingHeartRateEntry at-least-one (DM4)

Both properties stay individually optional; "at least one filled" is enforced twice:
the persist loop skips samples where both FIT values are nil (the parser already does
this), and the table carries a SQL CHECK constraint
(`restingHeartRate IS NOT NULL OR currentDayRestingHeartRate IS NOT NULL`) via GRDB
`t.check(sql:)` as a backstop.

### Nap removal end-to-end (Q5)
1. Delete `App/Persistence/Sleep/NapEntry.swift`.
2. Delete `Sources/GarminEntities/Sleep/FitNap.swift`; remove the `naps` property and
   init parameter from `Sources/GarminEntities/Sleep/FitSleepData.swift`; remove nap
   parsing from `Sources/GarminCore/Fit/Sleep/FitSleepParser.swift` (the parser
   stayed in GarminCore; only the model files moved to GarminEntities).
3. `PersistenceDatabase.swift`: remove the `nap_entries` table and
   `idx_nap_entries_device_id_start_date` (with Q7's `device_registration` table and
   the 12 Q8 tables added, the final schema is 38 tables / 33 indexes).
4. `App/Data/Sync/SyncPersistenceService.swift`: remove the nap dedup-key set and the
   insert loop over `data.naps`.
5. `App/Data/Sync/SyncPersistenceService+DebugData.swift`: remove
   `deleteAllRows(NapEntry.self, ...)`.
6. Tests: remove the nap round-trip in `App/PersistenceTests/PersistenceModelTests.swift`,
   the nap assertions in `DebugDataTests.swift` and `SyncPersistenceServiceTests.swift`,
   and the `FitNap` fixture construction in `SyncPersistenceServiceTests.swift`.

### Registration store relocation (Q7)

`DeviceRegistrationStore` (`App/Data/DeviceRegistrationStore.swift`) moves off
UserDefaults into the Persistence framework. It is the only persisted app-data
store outside SQLite; every other mechanism (export directory store, sync download
staging, debug logging, SnapshotCache) stays where it is.

1. New table `device_registration` in `createSchema` (final schema with Q8: 38
   tables / 33 indexes — no index needed on a single-row table): `id` PK (single-row table
   keyed by a fixed sentinel id), `hasRegisteredDevice` INTEGER NOT NULL (Bool,
   matching the established Bool-as-INTEGER pattern of `goal_entries.enabled`),
   `lastConnectedDeviceId` TEXT (nullable).
2. New `@Table("device_registration")` struct `DeviceRegistration` in
   `App/Persistence/` (e.g. `App/Persistence/DeviceRegistration.swift`), following
   the module's one-struct-per-table convention: `id: UUID`,
   `hasRegisteredDevice: Bool`, `lastConnectedDeviceId: String?`. The store always
   uses one fixed sentinel id for the single row.
3. Store rewrite: `DeviceRegistrationStore` no longer touches UserDefaults. It
   opens (or is injected with, for tests) a `DatabaseQueue` on the same shared
   store path `SyncPersistenceService` uses, reads the single `device_registration`
   row, and writes through to the database on every change. The Domain protocol
   `DeviceRegistrationRepository` API is unchanged: the sync properties
   (`isDeviceRegistered`, `lastConnectedDeviceId`) and the AsyncStream publishers
   keep reading from the existing Mutex-protected `StreamState` caches, and the
   async commands (`updateLastConnectedDevice`, `markDeviceRegistered`,
   `forgetDevice`) update both the cache and the database row. An async load step
   (awaited during DI setup in `GarminSyncIosApp.swift`, or lazy on first access)
   seeds the caches from the database row — defaulting to registered=false and
   deviceId=nil when no row exists yet.
4. Wiring: `GarminSyncIosApp.swift` constructs the store with the database queue
   and awaits the load; `SyncPersistenceService+DebugData.swift`'s debug clear
   (`forgetDevice`) keeps working through the same store.
5. Tests: update the tests that reference the store (e.g.
   `App/GarminSyncIosTests/Data/Background/BackgroundSyncManagerTests.swift`) to
   inject an in-memory database queue, and add store round-trip tests: registering
   and recreating the store against the same database restores the state;
   `forgetDevice` clears both the cache and the row.

### Typed tables for all newly parsed FIT data (Q8 — Option C chosen)

The user chose **Option C: typed tables** — one table per newly parsed sample
type, so all FIT data the parsers extract is persisted and queryable. The user
also confirmed **no backward compatibility is needed**: every schema change
applies to the fresh definition only (Q1).

**New `@Table` structs in the Persistence module** (one per table, following the
existing convention; each mirrors its GarminEntities source but declares its own
persistence enums because Persistence does not depend on GarminEntities — the
service maps GarminEntities enums → persistence enums at insert, same as DM1/DM2):

| Struct (new file in `App/Persistence/`) | Table | Columns (all optional except where noted) |
| --- | --- | --- |
| `Vo2MaxSample` | vo2_max_samples | timestamp (NOT NULL), vo2Max Double?, category enum (Int-raw: generic=0, cycling=1) — mirrors `FitMaxMetCategory`; invalid is filtered at parse |
| `HillScoreSample` | hill_score_samples | timestamp (NOT NULL), hillEndurance Int?, hillScore Int?, hillStrength Int?, level Int? |
| `TrainingReadinessSample` | training_readiness_samples | timestamp (NOT NULL), trainingReadiness Int?, level Int? |
| `RecoveryTimeSample` | recovery_time_samples | timestamp (NOT NULL), recoveryMinutes Int? (0 is a real reading; parser filters only negatives) |
| `EnduranceScoreSample` | endurance_score_samples | timestamp (NOT NULL), enduranceScore Int?, level Int? |
| `FunctionalMetricsSample` | functional_metrics_samples | timestamp (NOT NULL), cyclingLactateThresholdHr Int?, functionalThresholdPower Int?, runningLactateThresholdHr Int?, runningThresholdPower Int? |
| `TrainingStatusSample` | training_status_samples | timestamp (NOT NULL), status enum (Int-raw: paused=-1, noStatus=0, detraining=1, unproductive=2, overreaching=3, maintaining=4, recovery=5, peaking=6, productive=7, strained=8) — mirrors `FitTrainingStatus`; `paused` is synthesized by the parser |
| `DiveReadinessSample` | dive_readiness_samples | timestamp (NOT NULL), diveReadiness Int? |
| `EstimatedSleepSession` | estimated_sleep_sessions | onset, end, inProgress Bool, sleepMinutes Int, awakeMinutes Int, unknownMinutes Int, deepThreshold Double, remThreshold Double — all NOT NULL (non-optional in the source model); stages live in the child table |
| `EstimatedSleepStageSpan` | estimated_sleep_stage_spans | sessionID FK (CASCADE, owned child), startDate, endDate (NOT NULL), stage enum (Int-raw: awake=0, light=1, deep=2, rem=3, unknown=4) NOT NULL — mirrors `FitEstimatedSleepStage` which has no raw values, so the persistence enum defines them |
| `SleepRestlessMomentsSample` | sleep_restless_moments | timestamp (NOT NULL), restlessMomentsCount Int? |
| `RawSleepMinute` | raw_sleep_minutes | time (NOT NULL), kind enum (Int-raw: raw=0, awake=1, unmeasurable=2) NOT NULL — mirrors `FitRawSleepKind`, movement Double NOT NULL, heartRate Double? |

Every table carries `id PK` and `deviceID FK(devices)` like the existing sample
tables. `timestamp`/`time`/`onset` columns are NOT NULL because every parser
handler resolves a date or drops the sample (`guard let date else { return }`).

**Persist loops in `SyncPersistenceService`** (same pattern as the existing
sample tables — per-device dedup key set, skip already-present keys, insert):

1. `persistMonitoring`: one dedup + insert loop per new array — `vo2MaxSamples`,
   `hillScores`, `trainingReadinessSamples`, `recoveryTimeSamples`,
   `enduranceScoreSamples`, `functionalMetricsSamples`, `trainingStatusSamples`,
   `diveReadinessSamples` — keyed by timestamp per device.
2. `persistSleep`: loops for `estimatedSessions` (keyed by onset date per device;
   each session's `stages` array is inserted into `estimated_sleep_stage_spans`
   with the session id), `restlessMoments` (keyed by timestamp), and `rawMinutes`
   (keyed by time per device — one row per minute of the night).

**Enum mapping at insert:** the service maps GarminEntities enums
(`FitMaxMetCategory`, `FitTrainingStatus`, `FitRawSleepKind`,
`FitEstimatedSleepStage`) to the persistence enums defined on the new structs,
mirroring the DM1/DM2 mapping pattern.

## Affected files

| Path | Change |
| --- | --- |
| `App/Persistence/PersistenceDatabase.swift` (moved from `Sources/Persistence/`) | Rewrite: remove `DatabaseMigrator`; GRDB DDL schema — 38 tables, 33 indexes, NOT NULL tightening, resting-HR CHECK, `device_registration` table, 12 Q8 tables; keep queue configuration and `makeQueue` signature |
| `App/Persistence/Sleep/NapEntry.swift` (moved) | Delete |
| `App/Persistence/Sleep/SleepStageEvent.swift` (moved) | `stage` → String-raw enum |
| `App/Persistence/Metrics/GoalEntry.swift` (moved) | `type` → Int-raw enum; type statics replaced (recurrence constant stays) |
| `App/Persistence/Metrics/BatterySampleEntry.swift` → `DeviceBatterySampleEntry.swift` (moved) | Rename + `level` non-optional; table name unchanged |
| `App/Persistence/Metrics/HrvSample.swift`, `RespirationRateSample.swift`, `RestingMetabolicRateEntry.swift`, `StressSample.swift` (moved) | `value`/`rate`/`restingMetabolicRate`/`value` non-optional |
| `App/Persistence/Metrics/RestingHeartRateEntry.swift` (moved) | Doc note only (properties stay individually optional; CHECK enforces at-least-one) |
| `App/Persistence/` Q8 struct files (12 new) | Typed tables for all newly parsed FIT sample types (Q8) |
| `Sources/GarminEntities/Sleep/FitNap.swift` | Delete |
| `Sources/GarminEntities/Sleep/FitSleepData.swift` | Remove `naps` property + init parameter |
| `Sources/GarminCore/Fit/Sleep/FitSleepParser.swift` | Remove nap parsing |
| `App/Data/Sync/SyncPersistenceService.swift` + `+DebugData.swift`, `+BatteryHistory.swift`, `+MyDayStats.swift`, other `+*.swift` extensions | Remove nap code; battery rename references; persist-loop guards for required fields; enum mappings (stage, goal type); drop obsolete nil-checks |
| `App/GarminSyncIosWidget/SharedStoreHealthStatsRepository.swift` | Goal enum cases instead of raw-value statics |
| `App/Persistence/DeviceRegistration.swift` (new) | `@Table("device_registration")` struct for the Q7 registration state table |
| `App/Data/DeviceRegistrationStore.swift` | Q7 rewrite: UserDefaults → database queue write-through; sync API kept via StreamState caches; async load step |
| `App/GarminSyncIos/GarminSyncIosApp.swift` | Q7 wiring: construct the registration store with the database queue and await its load |
| `App/Persistence/` new struct files (Q8): `Vo2MaxSample.swift`, `HillScoreSample.swift`, `TrainingReadinessSample.swift`, `RecoveryTimeSample.swift`, `EnduranceScoreSample.swift`, `FunctionalMetricsSample.swift`, `TrainingStatusSample.swift`, `DiveReadinessSample.swift`, `EstimatedSleepSession.swift`, `EstimatedSleepStageSpan.swift`, `SleepRestlessMomentsSample.swift`, `RawSleepMinute.swift` | New `@Table` structs with persistence enums for the 12 Q8 tables |
| `App/Data/Sync/SyncPersistenceService.swift` | Q8 persist loops: dedup + insert for all 8 new `FitMonitoringData` arrays and the `FitSleepData` estimated sessions (+ spans), restless moments, and raw minutes |
| `App/PersistenceTests/PersistenceModelTests.swift` (moved from `Tests/PersistenceTests/`) | Nap test removal; enum round-trips; NOT NULL and CHECK tests; updated round trips |
| `App/GarminSyncIosTests/Data/Sync/SyncPersistenceServiceTests.swift`, `DebugDataTests.swift` | Nap assertion/fixture removal; updated round trips |
| `App/project.yml` | Add Persistence framework target + PersistenceTests unit-test target; rewire Data, widget (embed: true), widget tests, and app tests from the GarminSync package product to the Persistence target; register PersistenceTests in the scheme |
| `Package.swift` | Remove the Persistence product, target, and PersistenceTests test target; remove the sqlite-data package dependency (M2) |
| `Package.resolved` | Refresh via `swift package resolve` (sqlite-data and GRDB pins drop out of the SPM resolution) |
| `AGENTS.md`, `docs/ARCHITECTURE.md`, `docs/architecture/persistence.md` (and `fit-parsing.md`/`phases.md` where they name the package structure) | Concept-level update: Persistence is an app framework target, not an SPM package |

Domain and Presentation targets are unchanged: `MyDayStatsSnapshot.SleepStageEvent.stage`
stays `String` (the Data layer maps via `rawValue`). GRDB continues to arrive
transitively through the sqlite-data dependency (pinned 7.12.1, ba709ef3c) — now as a
direct dependency of the Persistence framework target, resolved by the Xcode project
(M2: sqlite-data is declared only in `App/project.yml`, not in `Package.swift`).

## Data migration and rollback

No data migration (Q1): the user confirmed no existing `persistence.sqlite` exists
(the app was uninstalled) and explicitly confirmed that **no backward compatibility
is needed** — every schema change in this plan (the folded final schema, the NOT
NULL tightening, the nap removal, the resting-HR CHECK, the Q7 `device_registration`
table, and all 12 Q8 tables) applies to the fresh definition only. The battery
rename is a Swift type rename with an unchanged table name, so it has no SQL impact.
The module relocation (M1) has no data impact either: same module name, same
database file, same code. Recorded consequence, accepted by the user: if a stale
database file from an older schema ever exists, `.ifNotExists` keeps its old schema
silently instead of failing — with no existing installs this case cannot occur.
Rollback is a plain revert of this change.

## Security and privacy

Unchanged: the store is local-only SQLite in the App Group container (D1); no
CloudKit, no network persistence, no secrets or configuration values involved. The
database file keeps the platform default file protection. The module relocation does
not change where the database file lives or who can read it.

## Compatibility

iOS 18.0 deployment target unchanged. The SPM package keeps swift-tools-version 6.2
and its remaining targets (GarminCore, GarminEntities, GarminProtobuf, GarminCoreTests)
with no sqlite-data dependency (M2). All GRDB APIs used above were verified against
the exact pinned revision (GRDB 7.12.1, ba709ef3c, resolved through sqlite-data 1.13.0);
enum columns were verified against the pinned swift-structured-queries 0.39.2 (72d536d5).
After the relocation the Persistence framework target declares the sqlite-data
`SQLiteData` product dependency in `App/project.yml` — the same pinned version
applies, now resolved by the Xcode project instead of the SPM manifest.

## Validation

1. `cd App && xcodegen` regenerates cleanly; build all targets and run the
   GarminSyncIos scheme's tests (GarminSyncIosTests, GarminSyncIosWidgetTests, and the
   new PersistenceTests) via the Xcode MCP tools — never `xcodebuild` directly, per
   AGENTS.md.
2. `swift build` and `swift test` on macOS now cover only the remaining SPM targets
   (GarminCoreTests) — the persistence model tests moved into the Xcode project and
   run on the iOS simulator instead. sqlite-data and GRDB are resolved by the Xcode
   project (M2), not by the SPM package; `swift package resolve` must succeed with
   them absent from `Package.swift`.
3. New/updated tests in `App/PersistenceTests/PersistenceModelTests.swift`:
   (a) two `makeQueue(path:)` calls on the same temporary file path both succeed
   (idempotency, N1); (b) duplicate `deviceId` insert raises a constraint violation;
   (c) device deletion nulls child `deviceID` without deleting child rows (ON DELETE
   SET NULL, D3); (d) `sqlite_master` lists exactly the 38 tables and 33 index names
   above, with no `nap_entries` and with `device_registration` and all 12 Q8 tables
   present; (e) both enums round-trip (stage and goal type) plus the Q8 enums
   (category, status, kind, span stage); (f) inserting a NULL into each of the five
   required columns raises; (g) a both-null resting-HR insert violates the CHECK;
   (h) `PRAGMA foreign_keys` is on; (i) the registration store round-trips: register,
   recreate the store against the same database, state restored; `forgetDevice`
   clears cache and row; (j) each Q8 persist loop stores its samples and a second
   identical sync creates no duplicates.
4. App test suites updated and passing: nap assertions/fixtures removed, enum
   mappings updated, required-field read sites updated.
5. `swiftformat --lint .` and `swiftlint` clean (`make check`), per AGENTS.md.
6. Manual smoke test on simulator: app and widget open the same shared store without
   errors (the widget must load the embedded Persistence framework — dyld check);
   BLE sync persists monitoring data; the Settings → Device battery history and the
   My Day body-battery chart render from their respective tables.

## Documentation

Concept level only, no file inventories or symbol names:

1. `AGENTS.md` — the "XcodeGen project" section lists the app targets and their
   dependency rules; update it to five framework/app targets with Persistence as a
   framework depending only on the SQLiteData package product.
2. `docs/ARCHITECTURE.md` and `docs/architecture/persistence.md` (plus
   `fit-parsing.md`/`phases.md` where they name the package structure) — describe
   Persistence as an app framework target alongside Domain, Data, and Presentation.
3. `docs/roadmaps/*.md` files are historical records of other items and stay
   untouched.

## Owning paths

| Path | Role |
| --- | --- |
| `App/Persistence/PersistenceDatabase.swift` + `App/Persistence/**` model files | Schema/queue rewrite, enum conversions, rename, required fields, nap deletion, Q8 typed tables (moved from `Sources/Persistence/`) |
| `App/PersistenceTests/PersistenceModelTests.swift` | New schema/constraint/enum tests (moved from `Tests/PersistenceTests/`) |
| `App/project.yml` | Persistence framework target + PersistenceTests target + dependency rewiring |
| `Package.swift`, `Package.resolved` | Remove Persistence product/target/test target; refresh resolution |
| `Sources/GarminCore/Fit/Sleep/` | End-to-end nap parsing removal |
| `App/Data/Sync/SyncPersistenceService.swift` + `+*.swift` extensions | Nap code removal, guards, enum mappings, rename references |
| `App/GarminSyncIosWidget/SharedStoreHealthStatsRepository.swift` | Goal enum cases |
| `App/Data/DeviceRegistrationStore.swift`, `App/Persistence/DeviceRegistration.swift` | Q7 registration store relocation (UserDefaults → `device_registration` table) |
| `App/GarminSyncIos/GarminSyncIosApp.swift` | Q7 store wiring and load |
| `App/GarminSyncIosTests/Data/Sync/`, `App/GarminSyncIosWidgetTests/` | Updated tests against the framework target |
| `AGENTS.md`, `docs/ARCHITECTURE.md`, `docs/architecture/persistence.md` | Concept-level documentation updates |

## Acceptance criteria

- AC1 — Owner: `App/Persistence/PersistenceDatabase.swift`. The file no longer contains `DatabaseMigrator`, `registerMigration`, or `migrate(_:)`; `makeQueue` creates the schema directly through GRDB DDL. *Unmet when:* grep for `DatabaseMigrator` or `registerMigration` in that file returns a hit.
- AC2 — Owner: `App/Persistence/PersistenceDatabase.swift`. The schema defines exactly 38 tables and 33 indexes: `nap_entries` and `idx_nap_entries_device_id_start_date` are absent, `device_registration` and all 12 Q8 tables (`vo2_max_samples`, `hill_score_samples`, `training_readiness_samples`, `recovery_time_samples`, `endurance_score_samples`, `functional_metrics_samples`, `training_status_samples`, `dive_readiness_samples`, `estimated_sleep_sessions`, `estimated_sleep_stage_spans`, `sleep_restless_moments`, `raw_sleep_minutes`) are present, and every other table, folded column, and index is present with its final constraints. *Unmet when:* `sqlite_master` after `makeQueue()` lists a different table or index set (e.g. `nap_entries` present, a Q8 table or index missing, or a folded column missing).
- AC3 — Owner: `App/Persistence/PersistenceDatabase.swift`. Every table is created with `options: [.strict, .ifNotExists]` and every index with `.ifNotExists`; a second `makeQueue(path:)` call on the same file path succeeds. *Unmet when:* the second call throws or `sqlite_master` lacks any of the 33 index names (e.g. `idx_workout_laps_workout_id`).
- AC4 — Owner: `App/Persistence/PersistenceDatabase.swift` with tests in `App/PersistenceTests/PersistenceModelTests.swift`. `devices.deviceId` and `pai_scores.date` carry SQL UNIQUE constraints and every device/workout foreign key declares ON DELETE SET NULL under the exact column names `deviceID`/`workoutID`. *Unmet when:* inserting a second device with the same `deviceId` does not raise a constraint violation, or deleting a device leaves child rows with a non-null `deviceID`.
- AC5 — Owner: `App/Persistence/PersistenceDatabase.swift`. All floating-point columns use GRDB `.real` (never `.double`), and `resting_heart_rate_entries` carries a CHECK requiring at least one of `restingHeartRate`/`currentDayRestingHeartRate` non-null. *Unmet when:* schema creation throws a datatype error on any table, `sqlite_master` shows a `DOUBLE` column, or a both-null resting-HR insert succeeds.
- AC6 — Owner: `App/Persistence/PersistenceDatabase.swift`. File-backed queues keep `journalMode = .wal` and `busyMode = .timeout(5)`, nil-path queues stay in-memory with GRDB defaults, and `makeQueue(path:)` keeps its exact signature and return type. *Unmet when:* the WAL/busy configuration is dropped, the signature changes, or a caller in `App/` fails to compile unmodified.
- AC7 — Owner: `App/Persistence/Sleep/SleepStageEvent.swift` and `App/Persistence/Metrics/GoalEntry.swift`. `stage` is a String-raw enum with cases `awake`, `light`, `deep`, `rem` (column stays TEXT); `type` is an Int-raw enum with raw values 0–6 (`time` through `activeMinutes`) (column stays INTEGER). *Unmet when:* either property is still `String`/`Int`, an enum case or raw value differs, or an enum round-trip test fails.
- AC8 — Owner: `App/Persistence/Metrics/` (`DeviceBatterySampleEntry.swift`, `HrvSample.swift`, `RespirationRateSample.swift`, `RestingMetabolicRateEntry.swift`, `StressSample.swift`) with `App/Persistence/PersistenceDatabase.swift`. `BatterySampleEntry` is renamed `DeviceBatterySampleEntry` (file and type; table `battery_samples` unchanged), and `level`, the hrv/stress `value`, `rate`, and `restingMetabolicRate` are non-optional properties with NOT NULL columns. *Unmet when:* the old type name remains anywhere, a property is still optional, or `sqlite_master` shows a nullable column for any of them.
- AC9 — Owner: `App/Persistence/`, `Sources/GarminCore/Fit/Sleep/`, `App/Data/Sync/`, and the test suites. Nap handling is removed end-to-end: `NapEntry.swift`, `FitNap.swift`, the `FitSleepData.naps` property, `FitSleepParser` nap handling, the service nap code, the debug delete, and all nap tests and fixtures are gone. *Unmet when:* grep for `NapEntry`, `nap_entries`, or `.naps` in `Sources/` and `App/` returns a hit.
- AC10 — Owner: `App/Data/Sync/SyncPersistenceService.swift` and its extensions. Every persist loop guards nil FIT values before inserting into a now-required column (battery `capacity`, respiration `rate`, stress `value`, resting metabolic rate, the resting-HR pair), and read sites drop the obsolete nil-checks on those properties. *Unmet when:* a persist loop constructs a required property from an optional FIT value without a guard, or a read site still nil-checks a non-optional property.
- AC11 — Owner: `App/PersistenceTests/PersistenceModelTests.swift` and the app test suites. Tests cover: idempotent double-open on one file, UNIQUE violations, ON DELETE SET NULL, the 38-table/33-index `sqlite_master` contents, enum round-trips for both DM enums and the Q8 enums, NOT NULL violations for the five required fields, the resting-HR CHECK, and the registration store round-trip; all existing round-trip tests pass updated. *Unmet when:* no test exercises any of these behaviors or a persistence test fails.
- AC17 — Owner: `App/Data/DeviceRegistrationStore.swift` with `App/Persistence/DeviceRegistration.swift` and `App/Persistence/PersistenceDatabase.swift`. `DeviceRegistrationStore` no longer references UserDefaults; it persists `hasRegisteredDevice` and `lastConnectedDeviceId` in the `device_registration` table through the database queue while keeping its sync Domain-protocol API via the in-memory `StreamState` cache. *Unmet when:* grep for `UserDefaults` in `DeviceRegistrationStore.swift` returns a hit, or registration state does not survive recreating the store against the same database.
- AC18 — Owner: `App/Persistence/PersistenceDatabase.swift` with the 12 Q8 struct files in `App/Persistence/`. The 12 Q8 tables and their 12 indexes exist with the specified columns, nullability, enum raw values, and the `estimated_sleep_stage_spans` CASCADE foreign key. *Unmet when:* any of the 12 tables or indexes is absent from `sqlite_master`, or a column differs from the plan (e.g. `vo2_max_samples.category` not an INTEGER enum column).
- AC19 — Owner: `App/Data/Sync/SyncPersistenceService.swift`. The persist loops store all 8 new `FitMonitoringData` sample arrays and the `FitSleepData` estimated sessions (with their stage spans), restless moments, and raw minutes, each with per-device dedup keys (timestamp/time/onset). *Unmet when:* a new sample array has no persist loop, or a second identical sync creates duplicate rows.
- AC12 — Owner: `App/project.yml` and `Package.swift`. Persistence is declared as a framework target in `App/project.yml` with sources at `App/Persistence/` and a sqlite-data dependency, and `Package.swift` no longer declares the Persistence product, target, or PersistenceTests test target; `cd App && xcodegen` regenerates cleanly. *Unmet when:* xcodegen fails, the generated project lacks the Persistence framework target, or `Package.swift` still declares Persistence.
- AC13 — Owner: `App/project.yml`. The Data, GarminSyncIosWidget, GarminSyncIosWidgetTests, and GarminSyncIosTests targets each depend on the `Persistence` target instead of the GarminSync package product, the widget target carries `embed: true` for Persistence, the new PersistenceTests unit-test target depends on the Persistence target and sqlite-data and is registered in the GarminSyncIos scheme's test targets, and the Data and GarminSyncIosTests targets declare the GarminEntities package product required by their GarminEntities imports. *Unmet when:* any of these targets still references the GarminSync package product Persistence, the widget target lacks the embed flag, PersistenceTests does not run in the scheme, or a target importing GarminEntities lacks the GarminEntities product dependency.
- AC14 — Owner: `App/Persistence/` and `App/PersistenceTests/`. The Persistence sources and model tests live under `App/` (`Sources/Persistence/` and `Tests/PersistenceTests/` no longer exist), and every `import Persistence` / `@testable import Persistence` statement compiles unchanged against the framework target. *Unmet when:* the old directories still exist or any file importing Persistence fails to compile.
- AC15 — Owner: `Package.swift` and `Package.resolved`. The SPM package exposes only the GarminCore, GarminProtobuf, and GarminEntities products, no longer depends on the sqlite-data package (M2), and `swift package resolve`, `swift build`, and `swift test` succeed for the remaining package targets. *Unmet when:* the Persistence product or target remains in `Package.swift`, the sqlite-data dependency remains in `Package.swift`, or package resolution or build fails.
- AC16 — Owner: `AGENTS.md`, `docs/ARCHITECTURE.md`, `docs/architecture/persistence.md`. The documentation describes Persistence as an app framework target alongside Domain, Data, and Presentation, at concept level. *Unmet when:* a documentation page still describes Persistence as an SPM package target.
