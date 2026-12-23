# Plan

## Goal

Replace the SwiftData persistence layer with the SQLiteData SPM package
(`https://github.com/pointfreeco/sqlite-data` — the `@Table`-macro SQLite
persistence package and SwiftData alternative, providing the `SQLiteData`
product) on the new layer-target base (`route/split-app-into-targets`
@ `0ad68df`). The repository contract layer stays unchanged (D2); only the
conforming implementation and the model definitions are swapped.

## Confirmed decisions (previous interview)

| ID | Decision |
| --- | --- |
| D1 | Local-only storage, no CloudKit. The SQLite database file lives in the app's Application Support directory; tests use an in-memory database. |
| D2 | The repository layer is unchanged: `GarminSyncPersistenceRepository` (`App/Data/Repositories/GarminSyncPersistenceRepository.swift`) keeps its exact method signatures and all its callers compile unmodified. |
| D3 | Constraints are enforced in SQL: UNIQUE on `devices.deviceId`, and foreign keys with ON DELETE SET NULL on every device and workout relationship. |
| D4 | App-level dedup is kept: the service still collects existing dedup keys per device and skips rows before insert; no SQL unique constraints are added on the timestamp/date dedup keys. |

## Assumptions (escalated)

| ID | Assumption |
| --- | --- |
| A1 | No data migration from the old SwiftData store. The existing `Sources/Persistence/PersistenceMigrationPlan.swift` documents "there are no data migrations (users reinstall the app fresh)"; the new SQLiteData store starts empty and the old SwiftData store file is abandoned. This follows the project's documented stance, but it does discard existing on-device sync history for current installs — flagged because it materially affects users. |

## Verified base structure (worktree @ 0ad68df)

| Target | Path | Notes |
| --- | --- | --- |
| Domain (framework) | `App/Domain/` | No dependencies; repository protocols + entities only |
| Data (framework) | `App/Data/` | Depends on Domain + SPM products GarminCore, GarminProtobuf, BLEKit, Persistence, HealthKitExport |
| Presentation (framework) | `App/Presentation/` | Domain only; the only localizing layer |
| GarminSyncIos (app) | `App/GarminSyncIos/` | DI composition root (`GarminSyncIosApp.swift` still exists) |
| GarminSyncIosTests | `App/GarminSyncIosTests/` | Data/, Domain/, Presentation/ subdirs |
| Persistence (SPM package) | `Sources/Persistence/` | Unchanged location; 21 `@Model` classes + schema/migration files |

## Work items

### 1. Package.swift — add the SQLiteData dependency

Add `.package(url: "https://github.com/pointfreeco/sqlite-data", from: <latest released
version compatible with swift-tools 6.2 / iOS 18 / macOS 15>)`, give the
`Persistence` target a dependency on the `SQLiteData` product, and refresh
`Package.resolved` (`swift package resolve`). The `Persistence` target currently
has no dependencies because SwiftData comes from the OS SDK; after conversion it
must depend on the package product.

### 2. Sources/Persistence/ — convert the 21 `@Model` classes to `@Table` structs

Each file keeps its name and its public property names/types so the service
mapping stays 1:1. `@Model final class` becomes a `@Table` struct;
`@Attribute(.unique)` becomes the package's unique-column constraint;
`@Relationship` becomes the package's foreign-key relationship with
ON DELETE SET NULL (D3). Exact macro syntax follows the SQLiteData README at
implementation time. Delete `PersistenceSchemaV3.swift`,
`PersistenceSchemaV4.swift`, and `PersistenceMigrationPlan.swift` — SwiftData
schema versioning no longer applies (see A1). Remove the
`#if canImport(SwiftData)` / `#endif` wrappers from every file.

| Model (file) | Table | Constraints / relationships |
| --- | --- | --- |
| `Device` | devices | `deviceId` UNIQUE (D3); no outgoing FK |
| `PaiScore` | pai_scores | `date` UNIQUE (existing `@Attribute(.unique)`); device FK ON DELETE SET NULL |
| `ActivitySample` | activity_samples | device FK ON DELETE SET NULL |
| `Workout` | workouts | device FK ON DELETE SET NULL |
| `WorkoutLap` | workout_laps | device FK + workout FK, both ON DELETE SET NULL |
| `ActivityRecord` | activity_records | device FK + workout FK, both ON DELETE SET NULL |
| `SleepSession` | sleep_sessions | device FK ON DELETE SET NULL |
| `SleepStageEvent` | sleep_stage_events | device FK ON DELETE SET NULL |
| `StressSample` | stress_samples | device FK ON DELETE SET NULL |
| `BodyBatterySample` | body_battery_samples | device FK ON DELETE SET NULL |
| `Spo2Sample` | spo2_samples | device FK ON DELETE SET NULL |
| `RespirationRateSample` | respiration_rate_samples | device FK ON DELETE SET NULL |
| `HrvSample` | hrv_samples | device FK ON DELETE SET NULL |
| `RestingHeartRateEntry` | resting_heart_rate_entries | device FK ON DELETE SET NULL |
| `RestingMetabolicRateEntry` | resting_metabolic_rate_entries | device FK ON DELETE SET NULL |
| `SleepAssessmentEntry` | sleep_assessment_entries | device FK ON DELETE SET NULL |
| `NapEntry` | nap_entries | device FK ON DELETE SET NULL |
| `SleepDisruptionEntry` | sleep_disruption_entries | device FK ON DELETE SET NULL |
| `HrvSummaryEntry` | hrv_summary_entries | device FK ON DELETE SET NULL |
| `WeightEntry` | weight_entries | device FK ON DELETE SET NULL |
| `BloodPressureEntry` | blood_pressure_entries | device FK ON DELETE SET NULL |

Property names, optionality, and value types are preserved exactly (e.g.
`timestamp: Date`, `heartRate: Int?`, `duration: TimeInterval?`) so no caller
or mapper changes beyond the storage API.

### 3. App/Data/SyncPersistenceService.swift — rewrite the storage backend

The actor confinement architecture is preserved: the actor solely owns the
SQLiteData `Database`/`ModelContext`, every public API stays `async`, and only
`Sendable` domain DTOs cross the boundary — no table row object leaves the
actor. Changes:

- Replace the lazy `ModelContainer`/`ModelContext` pair with the SQLiteData
  `Database` + context, created lazily on the actor's executor; file URL in
  Application Support (D1), injectable/in-memory for tests.
- Keep every public signature identical: `persist(_:deviceId:deviceName:)`,
  `persistStandalone(_:)`, `knownDevices()`, `persistedStats(deviceId:)`,
  `recordBatteryLevel(_:deviceId:deviceName:)`, `recordSync(deviceId:deviceName:)`
  (D2).
- Replace the `withModelContext` test hook with an equivalent
  context-scoped hook on the new API so tests keep asserting through the
  confinement boundary with Sendable projections only.
- Because `@Table` structs are value types, the persist helpers' in-memory
  linking (`workoutByStartDate`, `matchingWorkout`) must track inserted row
  identifiers instead of holding model instances; laps and records link to
  workouts by foreign key id.
- The single atomic save per import is preserved (one save call after all
  inserts of one `persist` invocation) so a failed save leaves no partial
  rows.
- `findOrCreateDevice` keeps its fetch-then-insert shape; the UNIQUE
  `deviceId` constraint (D3) is the backstop — on a constraint conflict the
  existing row is re-fetched and used.
- Keep app-level dedup (D4): `fetchForDevice`/`existingKeys` equivalents query
  the new store per device (nil device = standalone domain).

### 4. App/Data/SyncPersistenceService+*.swift — rewrite the extensions

`+DebugData.swift` (behind the existing `#if DEBUG`), `+HealthStats.swift`,
`+Insights.swift`, and `+MyDayStats.swift` are rewritten against the new fetch/
save API with identical public behavior; their `import SwiftData` becomes
`import SQLiteData` (or whatever the package's module name is) and the
`#if canImport(SwiftData)` wrappers are removed.

### 5. Remove every `#if canImport(SwiftData)` guard and its dead fallback

Verified guard inventory in the new base:

| File | Guard sites |
| --- | --- |
| `Sources/Persistence/*.swift` (24 files incl. schema/migration) | 1 each |
| `App/Data/SyncPersistenceService.swift` + 4 extensions | 1 each |
| `App/Data/GarminFileSyncService.swift` | 2 (the `syncPersistenceService` property, the persist call) |
| `App/GarminSyncIos/GarminSyncIosApp.swift` | 1 (the whole wiring block) |
| `App/GarminSyncIosTests/Data/{SyncPersistenceServiceTests, DebugDataTests, FitFileImportServiceTests, HealthStatsRepositoryTests}.swift` | 1 each |
| `App/GarminSyncIosTests/Domain/MyDayStatsTests.swift` | 2 |
| `Tests/PersistenceTests/PersistenceModelTests.swift` | 1 |

After removal, delete the code that only existed for the guard's `#else`
branch: the `NullMyDayStatsRepository` private struct at the bottom of
`GarminSyncIosApp.swift`, the `fitImportViewModel = nil` /
`NullHealthStatsRepository()` fallback wiring in `GarminSyncIosApp.init`, and
the `App/Data/NullHealthStatsRepository.swift` file (no remaining referencers).
The app always wires `SyncPersistenceService`, `FitFileImportService`,
`healthStatsRepository`, and `myDayStatsRepository`.

### 6. App/project.yml — declare the SQLiteData package

Add a `packages:` entry for `https://github.com/pointfreeco/sqlite-data` (same URL
as the SPM dependency, so Xcode merges the references) and add the `SQLiteData`
product as a package dependency of the `Data` target and the
`GarminSyncIosTests` target (both import it directly). Regenerate with
`cd App && xcodegen` (or `make configure`); the generated
`App/GarminSyncIos.xcodeproj` is not committed.

### 7. App/Presentation/ — drop the SwiftData-unavailable fallback

`FitImportViewModel` is now always available, so `ContentView.swift` and
`App/Presentation/Screens/Settings/SettingsScreen.swift` change
`fitImportViewModel: FitImportViewModel?` to non-optional and the Settings
import row always navigates to `FitImportScreen` (the "not available" state
becomes unreachable and is removed). Presentation still depends on Domain
only — no layer violation is introduced.

### 8. Doc-comment wording (code)

Update SwiftData mentions in doc comments to storage-agnostic wording:
`App/Domain/Repositories/FitFileImportRepository.swift`,
`App/Domain/Entities/DeviceInfo.swift`, `App/Domain/Entities/FitImportError.swift`,
`App/Data/FitFileImportService.swift`, and the protocol docs in
`GarminSyncPersistenceRepository.swift`. No signature changes.

### 9. Tests — rewrite in the new locations

- `Tests/PersistenceTests/PersistenceModelTests.swift`: rewrite against the
  SQLiteData API with an in-memory database; keep round-trip coverage for all
  21 tables; must still run on macOS via `swift test`.
- `App/GarminSyncIosTests/Data/SyncPersistenceServiceTests.swift`,
  `DebugDataTests.swift`, `FitFileImportServiceTests.swift`,
  `HealthStatsRepositoryTests.swift`, and
  `App/GarminSyncIosTests/Domain/MyDayStatsTests.swift`: remove the guards and
  replace `withModelContext` projections with the new context-scoped test hook;
  keep every existing behavioral assertion unchanged.
- Add constraint tests: inserting a second `Device` with the same `deviceId`
  violates the UNIQUE constraint, and deleting a device sets the device
  foreign key to NULL on its child rows without deleting the rows
  (ON DELETE SET NULL, D3).

### 10. Documentation (concept level)

Update the pages that name SwiftData as the persistence technology, at
concept level only (no file inventories or symbol names):
`README.md`, `docs/ARCHITECTURE.md`, and `docs/architecture/persistence.md`.
The `docs/roadmaps/*.md` files are historical records of other items and stay
untouched.

## Security and privacy

Local-only SQLite store in Application Support (D1); no CloudKit, no network
persistence. Health data remains on device; the only export stays the
existing user-toggle HealthKit export. No secrets, credentials, or
configuration values are involved. The database file uses the platform
default file protection; no change required.

## Migration and rollback

No data migration (A1): the SQLiteData store is created fresh at first launch;
`PersistenceSchemaV3/V4` and `PersistenceMigrationPlan` are deleted with the
SwiftData schema. Rollback is a plain revert of this change: the SwiftData
code path is restored and the new store file is simply never opened.

## Compatibility

iOS 18.0 deployment target and macOS 15 SPM platform unchanged;
swift-tools-version 6.2 unchanged. The SQLiteData package must support both
platforms at the pinned version — verify at dependency resolution time and
pin accordingly.

## Validation

- `swift build` and `swift test` on macOS (covers `PersistenceTests`,
  `HealthKitExportTests`, and the rest of the SPM test suites).
- `cd App && xcodegen` regenerates cleanly; build the app scheme and run
  `GarminSyncIosTests` via the Xcode MCP tools (never `xcodebuild` directly,
  per AGENTS.md).
- `swiftformat --lint .` and `swiftlint` clean (`make check`), per AGENTS.md.
- Manual smoke test on simulator: debug-menu seed/clear still works, a BLE
  sync persists rows, and the dashboard/My Day screens show the synced data.

## Owning paths

`Sources/Persistence/` (all 21 model files + deletion of the 3 schema files),
`Package.swift`, `Package.resolved`, `App/project.yml`,
`App/Data/SyncPersistenceService.swift` and its `+*.swift` extensions,
`App/Data/GarminFileSyncService.swift`, `App/Data/NullHealthStatsRepository.swift`
(deletion), `App/GarminSyncIos/GarminSyncIosApp.swift`,
`App/Presentation/ContentView.swift`,
`App/Presentation/Screens/Settings/SettingsScreen.swift`,
`App/Domain/Repositories/FitFileImportRepository.swift`,
`App/Domain/Entities/DeviceInfo.swift`, `App/Domain/Entities/FitImportError.swift`,
`App/Data/FitFileImportService.swift`, `App/Data/Repositories/GarminSyncPersistenceRepository.swift`
(doc comments only), `App/GarminSyncIosTests/`, `Tests/PersistenceTests/`,
`README.md`, `docs/ARCHITECTURE.md`, `docs/architecture/persistence.md`.

## Acceptance criteria

- AC1 — Owner: `Sources/Persistence/`. All 21 `@Model` classes are replaced by
  `@Table` structs with unchanged property names/types, and no `SwiftData`
  import or `@Model` remains in `Sources/Persistence/`. *Unmet when:* grep for
  `@Model` or `SwiftData` in `Sources/Persistence/` returns a hit.
- AC2 — Owner: `Package.swift` + `App/project.yml`. The SQLiteData package is
  declared in both files, the `Persistence` target depends on its product, and
  the `Data` and `GarminSyncIosTests` targets declare the product dependency;
  `cd App && xcodegen` regenerates without error. *Unmet when:* project
  generation fails or the `Data` target cannot import the SQLiteData module.
- AC3 — Owner: `App/Data/SyncPersistenceService.swift`. The service conforms to
  `GarminSyncPersistenceRepository` with every public method signature
  byte-identical to the current ones. *Unmet when:* any protocol requirement
  signature changed or a caller in `App/` fails to compile unmodified.
- AC4 — Owner: `Sources/Persistence/Device.swift` and the child model files.
  `devices.deviceId` carries a SQL UNIQUE constraint and every device/workout
  foreign key declares ON DELETE SET NULL. *Unmet when:* inserting two `Device`
  rows with the same `deviceId` does not raise a constraint violation, or
  deleting a device leaves child rows with a non-null dangling device
  reference.
- AC5 — Owner: `App/Data/SyncPersistenceService.swift`. Persisting the same
  `FitParseResult` twice for the same device stores no duplicate rows
  (app-level dedup, D4). *Unmet when:* a second identical `persist` call
  creates duplicate rows.
- AC6 — Owner: `App/Data/SyncPersistenceService.swift`. A failed persist leaves
  no partial rows behind (single atomic save per import). *Unmet when:* rows
  from a failed import are visible in a subsequent fetch.
- AC7 — Owner: `App/GarminSyncIos/GarminSyncIosApp.swift` +
  `App/Data/GarminFileSyncService.swift`. No `#if canImport(SwiftData)` guard
  remains anywhere in `App/` or `Sources/`, and the app always wires
  `SyncPersistenceService`, `FitFileImportService`, `healthStatsRepository`,
  and `myDayStatsRepository`. *Unmet when:* grep finds a remaining SwiftData
  guard, or any `nil`/"not available" fallback path is still reachable.
- AC8 — Owner: `App/GarminSyncIosTests/` + `Tests/PersistenceTests/`. All
  persistence tests run without SwiftData guards and pass on both `swift test`
  (SPM, macOS) and the `GarminSyncIosTests` scheme. *Unmet when:* a persistence
  test is skipped/guarded out or fails.
- AC9 — Owner: `App/Presentation/ContentView.swift` +
  `App/Presentation/Screens/Settings/SettingsScreen.swift`.
  `fitImportViewModel` is non-optional and the Settings import row always
  navigates to `FitImportScreen`. *Unmet when:* the "not available" fallback
  state is reachable.
- AC10 — Owner: `README.md`, `docs/ARCHITECTURE.md`,
  `docs/architecture/persistence.md`. These pages describe the SQLiteData
  store as the persistence technology at concept level. *Unmet when:* a doc
  page still names SwiftData as the persistence technology.
- AC11 — Owner: `Tests/PersistenceTests/PersistenceModelTests.swift` (or the
  `App/GarminSyncIosTests/Data/` suite). Constraint behavior is covered by
  tests: duplicate `deviceId` insert raises a violation, and device deletion
  nulls child foreign keys without deleting child rows. *Unmet when:* no test
  exercises either constraint behavior.
