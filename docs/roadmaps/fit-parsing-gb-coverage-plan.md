# Plan

Close the FIT parsing coverage gaps against Gadgetbridge (R1–R10) and move every FIT parse
model into a new, dependency-free library target of the Swift package (R11), for task
`fit-parsing-gb-coverage`.

This is plan v4: it adds R12 (type-safe parsed data — enums + validity, decision D8) on top
of v3. The route branch was rebased onto `origin/main` at `92fca67` (commit 4c736db removed
the full HealthKit integration: `Sources/HealthKitExport/`, the `HealthKitExport` target/product,
`Tests/HealthKitExportTests/`, `App/Data/Export/HealthKitExportService.swift` and the HealthKit
references in `App/project.yml` are all gone and out of scope). All owning paths were
re-verified against the current tree; `Sources/GarminCore/Fit/` and
`Tests/GarminCoreTests/Fit/` are unchanged by the rebase.

## Confirmed user decisions (from interview)

- **D1 — Parse-only scope**: R1–R10 decode into models only. No new `@Table` models, no
  `Persistence` schema change, no migration; `SyncPersistenceService` does not store the new
  data; UI surfacing is out of scope. Consequence: Gadgetbridge's cross-file raw-sleep
  re-estimation (`RawSleepNights.importMinutes`, which persists minutes and re-estimates the
  settled stretch across files) cannot be reproduced and is out of scope (see D5).
- **D2 — All FIT parse models move**: every model type under `Sources/GarminCore/Fit/` that
  represents parsed data (samples, data containers, `FitParseResult`, record/session/lap/
  event/hr-zone models) moves to the new library target. The parser classes
  (`FitActivityParser`, `FitMonitoringParser`, `FitSleepParser`, `FitHrvParser`,
  `FitVitalsParser`, `FitGoalsParser`, `FitSettingsParser`, `FitParserRegistry`,
  `FitFileTypeDetector`, `FitCompressedTimestampExpander`) stay in `GarminCore`.
- **D3 — New target in this package**: the new library is a new target + product in the
  existing `Package.swift`, alongside `GarminCore`, `GarminProtobuf` and `Persistence`.
  `GarminCore` depends on it. Target/product name: **`GarminEntities`**, sources under
  `Sources/GarminEntities/`.
- **D7 — GarminEntities is dependency-free (verbatim user wording)**: "FitModels should not
  depend on FITSwiftSDK. also rename FitModels to GarminEntities. it should be iwthout
  dependecies". The target is renamed from the v1 working name `FitModels` to `GarminEntities`
  and declares **no dependencies at all** — in particular no `FITSwiftSDK` product.
- **D8 — Type-safe parsed data (verbatim user wording, R12)**: "Enums + validity". Parsed
  fields that have a defined value set are modeled as strong enums (Gadgetbridge's
  `TrainingStatus` approach), unknown or out-of-set raw values map to `nil` instead of
  leaking through as raw integers, and Gadgetbridge's invalid-value filters are applied per
  field so only valid readings are parsed.
- **D9 — Determined enum scope for R12 (verified facts, not assumptions)**:
  - `FitTrainingStatusSample.status` becomes a new `FitTrainingStatus` enum in
    `GarminEntities` (port of GB `model/TrainingStatus.kt`: paused -1, noStatus 0, detraining
    1, unproductive 2, overreaching 3, maintaining 4, recovery 5, peaking 6, productive 7,
    strained 8; `init?(rawValue:)` returns `nil` for unknown values). The paused synthesis
    stays `.paused` (raw -1, synthesized only — never read from the file). File raw values
    0...8 map via `rawValue`; an unknown raw value (e.g. 9...255) maps to `nil` — R12
    deliberately does not leak raw integers the way GB's `Integer` storage does.
  - `FitMaxMetCategory` (the D6 copy: generic = 0, cycling = 1, invalid = 0xFF) keeps its
    raw-value mapping; an unknown raw value maps to `nil`.
  - The level fields (`hill_score` level = 4, `training_readiness` level = 1,
    `endurance_score` level = 1) have **no defined value set** — verified: GB's
    `fit_profile.json` enumerations contain no Level/TrainingStatus/DiveReadiness/HillScore
    enumeration, these fields are ENUM base with no named type, and GB's `FitImporter` reads
    them as raw `Integer`. They remain raw `Int?` (stored unfiltered, as GB stores them as
    `extra`). `dive_readiness` is UINT8 numeric (GB `addMetric`), not an enum. This is
    recorded so the user can object if they know of value sets for these fields.

## Determined design decisions (architect; from repo + Gadgetbridge reference, not user-owned)

- **D4 — Estimated-night representation (interview question b, resolved)**: estimated
  raw-sleep nights get a **new dedicated model** `FitEstimatedSleepSession` in
  `GarminEntities`, never the existing `FitSleepSession`. `FitSleepSession` models a
  watch-reported in-bed window (event start/stop) with stage events built from `sleep_level`
  messages; an estimated night is onset-based with heuristic stages. Gadgetbridge deliberately
  keeps estimated data in separate structures "so the watch's own stages are never overwritten
  or deleted" (`RawSleepStream.stageSamples`) and marks estimated events with
  `ESTIMATED_SLEEP_DATA = -2`. `FitSleepData` gains `estimatedSessions: [FitEstimatedSleepSession]`.
- **D5 — Estimation fidelity (interview question c, resolved)**: the #4048 night estimation
  is a **full port of Gadgetbridge's `SleepStageEstimator`** (`SleepStageEstimator.kt` +
  `SleepMinute.kt` + `SleepLabels.kt` incl. Webster rescoring — pure, deterministic, ~730
  lines Kotlin), scoped to **per-file** estimation over the minutes collected from one FIT
  file. R1 names "the Gadgetbridge #4048 fallback" (the user's own words: "night estimation,
  GB #4048 fallback"); the fallback's algorithm is `SleepStageEstimator`. A simplified
  heuristic was rejected: it would substitute a different algorithm for the named reference
  without any repo support. Cross-file settling stays out of scope per D1.
- **D6 (per D7) — SDK enums inside GarminEntities**: because `GarminEntities` has zero
  dependencies (D7), the FITSwiftSDK enums that moved models reference are **copied into
  `GarminEntities`** as `Fit`-prefixed enums with **identical raw values** (full case lists,
  including `invalid = 0xFF`), and the `GarminCore` parsers **map** SDK-decoded values to the
  `GarminEntities` values via `FitX(rawValue: sdkValue.rawValue)` at model construction.
  The nine enums involved (all verified in the moved model files and the new R2 model):

  | SDK enum (FITSwiftSDK) | Cases | Used by moved model | GarminEntities copy |
  |---|---|---|---|
  | `Sport` | 83 | `FitActivityData.sports`, `FitWorkoutSession.sport`, `FitGoalSample.sport` | `FitSport` |
  | `SubSport` | 114 | `FitWorkoutSession.subSport`, `FitGoalSample.subSport` | `FitSubSport` |
  | `Event` | 47 | `FitActivityEvent.event` | `FitEvent` |
  | `EventType` | 11 | `FitActivityEvent.eventType` | `FitEventType` |
  | `GoalRecurrence` | 7 | `FitGoalSample.recurrence` | `FitGoalRecurrence` |
  | `Gender` | 3 | `FitUserProfileSample.gender` | `FitGender` |
  | `Spo2MeasurementType` | 5 | `FitSpo2Sample.mode` | `FitSpo2MeasurementType` |
  | `SleepDisruptionSeverity` | 5 | `FitSleepDisruption.severity` | `FitSleepDisruptionSeverity` |
  | `MaxMetCategory` | 3 | new `FitVo2MaxSample.category` (R2) | `FitMaxMetCategory` |

  Notes: `Fit`-prefixed names avoid ambiguity in `GarminCore` files that import both
  modules. The mapping is total because raw values are copied identically; an SDK value with
  an unknown future raw value maps to `nil`. `FitActivityRecord.swift` imports
  `FITSwiftSDK` today but names no SDK type — that import is dropped in the move (a
  zero-dependency target cannot import `FITSwiftSDK`). `SleepLevel` is used only inside
  `FitSleepParser` (parser-side, `GarminCore` keeps its `FITSwiftSDK` dependency) and is
  never exposed by a model, so no copy is needed for it.

## Requirements covered

- **R1**: Parse `sleep_data_info` (global 273) + `sleep_data_raw` (global 274) into a raw
  minute stream, and estimate sleep nights when every reported `sleep_level` is awake or
  unmeasurable — full per-file port of the Gadgetbridge #4048 fallback (D5).
- **R2**: Parse `max_met_data` (global 229, typed `MaxMetDataMesg`): vo2Max + maxMetCategory
  (category exposed as `GarminEntities.FitMaxMetCategory`, mapped per D6).
- **R3**: Parse `hill_score` (global 402): hillEndurance, hillScore, hillStrength, level.
- **R4**: Parse `training_readiness` (global 369): trainingReadiness + level.
- **R5**: Parse `metric_recovery` (global 284): recoveryMinutes; 0 is a valid reading.
- **R6**: Parse `endurance_score` (global 403): enduranceScore + level.
- **R7**: Parse `functional_metrics` (global 356): cycling LTHR, FTP, running LTHR, running
  threshold power.
- **R8**: Parse `load_history` (global 232): trainingStatus; the "paused" record (status
  absent, field 9 present) yields status -1.
- **R9**: Parse `dive_readiness` (global 418): diveReadiness.
- **R10**: Parse `sleep_restless_moments` (global 382): restlessMomentsCount.
- **R11**: Move all FIT parse models to the new zero-dependency `GarminEntities` target (D2,
  D3, D7), with the SDK-enum copy + parser mapping layer (D6).
- **R12**: Type-safe parsed data (D8): model fields with defined value sets as strong enums
  in `GarminEntities` (`FitTrainingStatusSample.status` → `FitTrainingStatus`; category already
  `FitMaxMetCategory`), map unknown/out-of-set raw values to `nil`, and apply GB's
  invalid-value filters per field (<= 0 / NaN for metric values with the documented
  exceptions; invalid sentinels decode as absent).

## Owning paths

Declared here, inside the `# Plan` section, so it covers every criterion below. All paths
were re-verified against the current tree at `92fca67`:

- `Package.swift` (modified) — new `GarminEntities` library product + target with **no
  dependencies** (`.target(name: "GarminEntities")`); `GarminCore` gains the `GarminEntities`
  dependency (its `FITSwiftSDK` and `SwiftProtobuf` products stay); `GarminCoreTests` test
  target gains `GarminEntities`. The package's products become exactly `GarminCore`,
  `GarminProtobuf`, `Persistence`, `GarminEntities` — the `HealthKitExport` product no longer
  exists on main and needs no change.
- `Sources/GarminEntities/` (new target root, zero dependencies) — `FitParseResult.swift` plus
  the moved model subtrees `Activity/`, `Goals/`, `Metrics/`, `Samples/`, `Settings/`, `Sleep/`
  (all model files moved from `Sources/GarminCore/Fit/`, public API unchanged except the enum
  types below), and `Types/FitProfileEnums.swift` (new) — the nine `Fit`-prefixed enum copies
  with identical raw values (D6) plus `FitTrainingStatus` (R12/D9, port of GB
  `model/TrainingStatus.kt` with `init?(rawValue:)` returning `nil` for unknown values).
- `Sources/GarminEntities/Samples/` (new files) — the R2–R10 sample models: `FitVo2MaxSample`
  (category: `FitMaxMetCategory?`), `FitHillScoreSample`, `FitTrainingReadinessSample`,
  `FitRecoveryTimeSample`, `FitEnduranceScoreSample`, `FitFunctionalMetricsSample`,
  `FitTrainingStatusSample` (status: `FitTrainingStatus?`, R12/D9), `FitDiveReadinessSample`,
  `FitSleepRestlessMomentsSample`.
- `Sources/GarminEntities/Sleep/` (new files) — `FitRawSleepMinute` (+ `FitRawSleepKind`),
  `FitEstimatedSleepSession`, `FitEstimatedSleepStageSpan`, `FitEstimatedSleepStage`.
- `Sources/GarminEntities/Metrics/FitMonitoringData.swift` and
  `Sources/GarminEntities/Sleep/FitSleepData.swift` (moved, modified) — containers gain the
  new sample arrays (`vo2MaxSamples`, `hillScores`, `trainingReadinessSamples`,
  `recoveryTimeSamples`, `enduranceScoreSamples`, `functionalMetricsSamples`,
  `trainingStatusSamples`, `diveReadinessSamples`; `rawMinutes`, `estimatedSessions`,
  `restlessMoments`).
- `Sources/GarminCore/Fit/Metrics/FitMonitoringParser.swift` (modified) — typed
  `MaxMetDataMesg` listener (R2, mapping `MaxMetCategory` → `FitMaxMetCategory` per D6) plus a
  generic `MesgListener` filtering on `mesgNum` for globals 402/369/284/403/356/232/418
  (R3–R9); new sample arrays on the parser; the `load_history` handler maps the raw
  `training_status` field to `FitTrainingStatus` via `init?(rawValue:)` (R12/D9) and
  synthesizes `.paused` when the status is absent but field 9 is present.
- `Sources/GarminCore/Fit/Sleep/FitSleepParser.swift` (modified) — generic `MesgListener` for
  globals 273/274/382 (R1, R10); raw-stream feeding from the existing `sleep_level` listener;
  post-parse fallback trigger and estimation (D5); SDK `SleepLevel` stays parser-internal.
- `Sources/GarminCore/Fit/Sleep/FitRawSleepStream.swift` (new) — minute-stream collection:
  slot timing from `sleep_data_info`, half-float decoding of `sleep_data_raw` rows, awake /
  unmeasurable level minutes (R1).
- `Sources/GarminCore/Fit/Sleep/FitSleepStageEstimator.swift` (new) — full port of
  Gadgetbridge's `SleepStageEstimator` (D5): minute grid, Cole–Kripke sleep/wake scoring,
  Webster rescoring, break/block finding, HR-baseline stage classification with the sanity
  loop; `estimateAll` over the file's minutes.
- `Sources/GarminCore/Fit/Activity/FitActivityParser.swift`, `FitGoalsParser.swift`,
  `FitSettingsParser.swift`, `FitHrvParser.swift`, `FitVitalsParser.swift` and the sleep parser
  (modified) — the D6 mapping layer: every place a parser constructs a moved model with an SDK
  enum value converts it via `FitX(rawValue:)` (e.g. `FitWorkoutSession(sport:)` now receives
  `FitSport?`, built from the SDK `Sport`); `FitActivityRecord.swift`'s leftover
  `import FITSwiftSDK` is dropped in the move.
- `Sources/GarminCore/Fit/FitParserRegistry.swift`, `FitFileTypeDetector.swift`,
  `FitCompressedTimestampExpander.swift` (modified, imports only) — stay in `GarminCore`, gain
  `import GarminEntities` where moved types are named (D2).
- `App/project.yml` (modified) — the `Data` and `GarminSyncIosTests` targets declare the
  `GarminEntities` package product (their current products are GarminCore, GarminProtobuf,
  Persistence, SQLiteData); regenerate with `make configure` (`cd App && xcodegen`). The
  widget, widget-test, Domain, Presentation and app targets declare no Fit-model products and
  stay unchanged.
- App `Data` framework files that name moved Fit model types (verified against the current
  tree) gain `import GarminEntities`: `App/Data/Sync/SyncPersistenceService.swift` (names
  `FitParseResult`, all seven data containers, `FitWorkoutSession`, `SleepStage`),
  `App/Data/Sync/SyncPersistenceService+DebugData.swift` and
  `App/Data/Sync/SyncPersistenceService+MyDayStats.swift` (same), `App/Data/Sync/FitFileImportService.swift`
  (names `FitParseResult`), `App/Data/Repositories/GarminSyncPersistenceRepository.swift`
  (names `FitParseResult`). Files that import `GarminCore` but name no moved type
  (`GarminFileSyncService.swift` — only `FitParserRegistry`, which stays; `GarminSyncFileTypeMapper.swift`,
  `BLEGarminRepository.swift`, `LiveMetricsService.swift`, `DebugLoggingController.swift`) need
  no change. The persist switch in `SyncPersistenceService` keeps its existing cases (D1: new
  data is not stored). `App/Data/Export/HealthKitExportService.swift` no longer exists and is
  out of scope.
- App test files under `App/GarminSyncIosTests/` that import `GarminCore` and name moved Fit
  model types gain `import GarminEntities` (verified examples: `Data/Sync/SyncPersistenceServiceTests.swift`,
  `Data/Sync/GarminFileSyncServiceTests.swift`, `Data/Sync/FitFileImportServiceTests.swift`,
  `Data/Sync/DebugDataTests.swift`, `Domain/UseCases/Dashboard/MyDayStatsTests.swift` which
  constructs `FitParseResult`/`.sleep(FitSleepData(...))`); the generated
  `Generated/AutoMockable.generated.swift` is regenerated by sourcery and picks up whatever
  the regeneration produces. Test files that match only Domain/Presentation-side `SleepStage`
  names (e.g. `Presentation/Components/SleepStageStripViewTests.swift`) do not import
  `GarminCore` and need no change. `App/Domain` names no Fit model in code (it mentions
  `FitParseResult` only in doc comments deliberately) and keeps its strict no-SPM-dependency
  rule.
- `Tests/GarminCoreTests/Fit/**` (modified) — test files naming moved types import
  `GarminEntities` (enum expectations use the `Fit`-prefixed copies); new parser tests for
  R1–R10 with synthetic FIT messages. `Tests/HealthKitExportTests/` no longer exists and is
  out of scope.
- `Tests/GarminCoreTests/FitTestMessageWriter.swift` (new, test helper) — byte-level FIT
  writer emitting definition + data records for arbitrary global/field numbers, because the
  FITSwiftSDK profile does not type the untyped target messages.
- `docs/architecture/fit-parsing.md` (modified, concept level only) — the page exists on the
  current tree but still describes the removed HealthKit export (its intro, import section and
  file-types section mention HealthKit export, a feature that no longer exists on main). It is
  updated to (a) describe that parsed FIT models live in a dedicated, dependency-free
  `GarminEntities` library target separate from the parser classes, and (b) describe the
  additional metric messages and the raw-sleep fallback parsing coverage, while (c) dropping
  the stale HealthKit export descriptions. No file inventories, symbol names, message numbers
  or config values are copied into `docs/`.

## Architecture and data flow

### 1. The `GarminEntities` target (R11, D2/D3/D7)

`Package.swift` gains `.library(name: "GarminEntities", targets: ["GarminEntities"])` and
`.target(name: "GarminEntities")` with **no dependencies** (D7). `GarminCore` adds
`"GarminEntities"` to its target dependencies and keeps its `FITSwiftSDK`/`SwiftProtobuf`
products. All model files move from `Sources/GarminCore/Fit/` to `Sources/GarminEntities/`
preserving their relative structure (`Activity/`, `Goals/`, `Metrics/`, `Samples/`, `Settings/`,
`Sleep/`, plus `FitParseResult.swift` at the target root); AGPL headers stay. Parser classes,
the registry, the detector and the timestamp expander stay in `GarminCore` and gain
`import GarminEntities` where they name moved types. `GarminFileType` and `GarminTimeUtils`
live in `Sources/GarminCore/Utils/` (outside `Fit/`) and do not move.

**Zero-dependency enum layer (D6, per D7).** `Sources/GarminEntities/Types/FitProfileEnums.swift`
defines the nine `Fit`-prefixed enums (table in the decisions section) with the full case
lists and raw values copied identically from the FITSwiftSDK profile types, including
`invalid = 0xFF`. Moved model properties that today are typed with SDK enums are retyped to
the copies (`FitWorkoutSession.sport: FitSport?`, `FitSpo2Sample.mode:
FitSpo2MeasurementType?`, `FitVo2MaxSample.category: FitMaxMetCategory?`, etc.). The parsers
(staying in `GarminCore`, which keeps `FITSwiftSDK`) perform the mapping at construction:
`FitX(rawValue: sdkValue.rawValue)`, which is total because the raw values are identical;
an unknown future raw value maps to `nil`. No `import FITSwiftSDK` may remain anywhere under
`Sources/GarminEntities/` — `FitActivityRecord.swift`'s leftover import is dropped.

Downstream targets (current tree at `92fca67`):

- `GarminProtobuf`: imports `GarminCore` but names no Fit model — unchanged.
- `Persistence`: unchanged.
- App `Data` framework: the files listed in Owning paths that name moved Fit model types gain
  `import GarminEntities`; `App/project.yml` adds the `GarminEntities` package product to the
  `Data` target.
- App `GarminSyncIosTests`: adds the `GarminEntities` package product in `App/project.yml`;
  test files that name moved Fit model types import it. The widget, widget-test, app,
  `Presentation` and `Domain` targets name no Fit model in code (verified) and stay unchanged.
- `Tests/GarminCoreTests` (SPM): the test target gains `GarminEntities`; Fit test files gain
  `import GarminEntities` (plain import — the models are `public`; `@testable import
  GarminCore` keeps covering the parser classes). Fixture building keeps using the SDK
  `Encoder` exactly as the existing tests do.
- The deleted `HealthKitExport` target and its tests are not part of this plan.

### 2. Generic message handling for untyped FIT messages (R2–R10)

FITSwiftSDK 21.223.0 types only `MaxMetDataMesg` (global 229) among the ten target messages.
For the rest, the decoder still creates a message (generic `Mesg`, `mesgNum` set, fields
decoded per the file's own message definition) and `MesgBroadcaster.onMesg` first dispatches
every message to generic `MesgListener`s. Both parsers therefore conform to `MesgListener`,
register via `broadcaster.addListener(self as MesgListener)`, and switch on `mesg.mesgNum`,
reading fields through `mesg.getFieldValue(fieldNum:)` — the same precedent as the body-energy
field in `FitMonitoringParser`. Field numbers come from Gadgetbridge's authoritative
`FitCodeGenerator/src/main/resources/fit_profile.json`:

| Message | Global | Fields used |
|---|---|---|
| `max_met_data` | 229 | vo2_max = 2, max_met_category = 8 (typed getters; category mapped to `FitMaxMetCategory` per D6) |
| `hill_score` | 402 | hill_score = 0, hill_strength = 1, hill_endurance = 2, level = 4, timestamp = 253 |
| `training_readiness` | 369 | training_readiness = 0, level = 1, timestamp = 253 |
| `metric_recovery` | 284 | recovery_minutes = 0 (no time field — running reference) |
| `endurance_score` | 403 | endurance_score = 0, level = 1, timestamp = 253 |
| `functional_metrics` | 356 | functional_threshold_power = 4, running_lactate_threshold_power = 7, running_lactate_threshold_hr = 8, cycling_lactate_threshold_hr = 9, timestamp = 253 |
| `load_history` | 232 | training_status = 2, timestamp = 253; field 9 = paused qualifier (vendor field, absent from the profile) |
| `dive_readiness` | 418 | dive_readiness = 2, local_timestamp = 1, timestamp = 253 |
| `sleep_restless_moments` | 382 | sleep_start = 0, restless_moments_count = 1 (no field 253) |
| `sleep_data_info` | 273 | sample_length = 1, local_timestamp = 2, timestamp = 253 |
| `sleep_data_raw` | 274 | bytes = 0 (20 bytes = 10 little-endian half-floats) |

None of the required untyped fields carries a profile scale/offset (verified against
`fit_profile.json`), so raw field values are the correct readings; `max_met_data` vo2Max is
read through the typed getter, which already applies the scale of 10. Numeric fields are
normalized across base types with the existing `numericFieldValue` approach.

### 3. Monitoring-file metrics (R2–R9)

`FitMonitoringParser` (file types monitor/monitorA/monitorDaily/metrics/device58/summary/
totals per `FitParserRegistry`) gains:

- A typed `MaxMetDataMesgListener` for R2: `FitVo2MaxSample(timestamp:vo2Max:category:)` with
  `vo2Max: Double?` (scaled) and `category: FitMaxMetCategory?` (mapped from the SDK
  `MaxMetCategory` per D6).
- A generic `MesgListener` switch for R3–R9 producing one sample struct per message:
  `FitHillScoreSample` (hillEndurance, hillScore, hillStrength, level), `FitTrainingReadinessSample`
  (readiness, level), `FitRecoveryTimeSample` (recoveryMinutes), `FitEnduranceScoreSample`
  (score, level), `FitFunctionalMetricsSample` (cyclingLactateThresholdHr,
  functionalThresholdPower, runningLactateThresholdHr, runningThresholdPower),
  `FitTrainingStatusSample` (status: `FitTrainingStatus?`, R12/D9), `FitDiveReadinessSample`
  (readiness).
- New `public private(set)` arrays on the parser and the matching fields on
  `FitMonitoringData` (which moves to `GarminEntities` in the same change).

Deviations from Gadgetbridge's storage shape, both deliberate and lossless:

- R3/R7: Gadgetbridge emits one generic metric sample per value with `level`/LTHR as `extra`;
  the typed structs keep each field independently, so a value that Gadgetbridge would drop
  (<= 0) is stored as `nil` while its siblings survive. No information is lost.
- R8: Gadgetbridge's `reportsTrainingStatus()` gate queries the device capability database —
  a persistence concern that cannot run under D1. The parse-only port qualifies the paused
  record by field-9 presence alone; the synthesized value is `.paused` (raw -1,
  `TrainingStatus.PAUSED_VALUE` in GB `TrainingStatus.kt`: PAUSED -1, NO_STATUS 0, DETRAINING
  1, UNPRODUCTIVE 2, OVERREACHING 3, MAINTAINING 4, RECOVERY 5, PEAKING 6, PRODUCTIVE 7,
  STRAINED 8 — the value table lives on the `FitTrainingStatus` enum, R12/D9).

### 4. Raw sleep stream and night estimation (R1)

`FitSleepParser` (file types sleep/slpDisr) gains a generic `MesgListener` for globals
273/274/382 plus stream feeding from its existing `sleep_level` listener. Collection lives in
the new `FitRawSleepStream` (port of `RawSleepStream.kt`):

- `sleep_data_info`: when its timestamp resolves, it sets the stream start and the step
  (`sample_length` when within 1...3600 s, else the 60 s default) and resets the slot counter;
  a second info message resets the stream again (Gadgetbridge logs a warning and re-calls
  `onInfo`). Without a resolvable timestamp the info message is ignored.
- `sleep_data_raw`: every row increments the raw count. The row's 20 bytes decode ten
  little-endian IEEE-754 half-precision floats (port of `FitSleepDataRaw.halfToFloat`);
  movement is field index 8 (kept when finite and >= 0, else treated as 0), heart rate is
  index 9 (kept only within 25...250 bpm). Before any info message the row is counted but
  produces no minute and no slot advance; afterwards the minute is placed at
  `start + slot * step` and the slot advances.
- `sleep_level`: after an info message, every level message advances the slot; awake (1) and
  unmeasurable (0) levels additionally append a minute at their own timestamp (or the slot
  time when absent). The existing session-building behavior (which requires a timestamp) is
  unchanged; the SDK `SleepLevel` enum stays parser-internal.

Fallback trigger (port of `FitImporter.processRawSleepSamples`): after parsing, estimation
runs only when at least one raw row was seen **and** no `sleep_level` message reported light,
deep or rem (all reported stages awake/unmeasurable, or none). `FitSleepStageEstimator`
(full port per D5) then runs `estimateAll` semantics over the file's collected minutes and
produces `FitEstimatedSleepSession` values (onset, end, inProgress, stage spans, sleep /
awake / unknown minute counts, deep/rem thresholds) collected into
`FitSleepData.estimatedSessions`; the raw minutes are exposed as
`FitSleepData.rawMinutes: [FitRawSleepMinute]`. The estimator port covers the minute grid
(sorted, last-wins dedupe, missing minutes as unmeasurable), Cole–Kripke weights
(0.29, 0.42, 0.23, 0.31, 1.00, 0.36, 0.25; center 4), Webster rescoring (3 passes), breaks
(>= 45 min), blocks (onset/end runs >= 10 min, window >= 180 min, >= 150 sleep minutes), the
HR-baseline stage classification (smoothing half 2, baseline half 45, deviation half 3,
movement half 2, wake run 3, REM latency 60, post-wake light 10) with the deep/rem sanity
loop (shares 0.10–0.25 / 0.15–0.30, step 0.1, max 8 iterations) and the run smoothing
(min segment 5, bridge 2). All constants are ported unchanged from
`SleepEstimatorConfig` defaults.

### 5. Sleep restless moments (R10)

`sleep_restless_moments` (global 382): `restless_moments_count` (field 1) produces
`FitSleepRestlessMomentsSample(timestamp:count:)` whenever the count is non-nil (Gadgetbridge
applies no <= 0 filter here). Timestamp resolution: field 253 when present, else
`sleep_start` (field 0), else the file running reference.

### 6. Validity filtering parity with Gadgetbridge (R12)

Two layers of invalid-value handling, matching Gadgetbridge:

1. **Decode-time invalid sentinels.** Every FIT base type has an invalid sentinel; both
   decoders drop those values at read time — Gadgetbridge's `baseTypes` return `null` when the
   raw value equals the invalid sentinel (or falls outside the type's min/max), and FITSwiftSDK's
   `FieldBase` checks `baseType.isInvalid(value)` while reading. A sentinel value (e.g. `0xFF`
   for uint8) therefore reaches the parsers as an absent field, never as a reading.
2. **Parser-level filters (GB `FitImporter.addMetric`).** Gadgetbridge drops a value when the
   timestamp is null, the value is null, `<= 0`, or NaN. The port applies that filter per
   field: a field failing it is stored as `nil`, and a message whose timestamp does not
   resolve and whose fields are all `nil` produces no sample. Additionally, per R12/D9, an
   enum-typed field whose raw value is outside its defined set maps to `nil` (it does not
   leak through as a raw integer).

Explicit exceptions, matching Gadgetbridge:

- R5 `metric_recovery`: `recoveryMinutes >= 0` is accepted — **0 is a real reading**
  ("fully recovered"), not a sentinel.
- R8 `load_history`: no <= 0 filter on the status (0 = `.noStatus` is kept); the paused record
  (status absent, field 9 present) is synthesized as `.paused`; an unknown raw status value
  (outside 0...8) maps to `nil` per R12/D9 — it does not leak through as a raw integer.
- R10 `sleep_restless_moments`: the count is kept whenever non-nil.
- `level` fields are stored raw when present, with no validity filter and no enum (no defined
  value set exists — verified in D9); the `max_met_category` field is exposed as the
  `GarminEntities` `FitMaxMetCategory` copy per D6, with unknown raw values mapping to `nil`.

### 7. Timestamp resolution

Order per message: field 253 (standard timestamp) → the message's designated time field
(`sleep_start` for restless moments; `local_timestamp` where present) → the file's running
reference timestamp (the `lastMonitoringTimestamp` threading already in
`FitMonitoringParser`, extended to the sleep parser) → nil (sample dropped, matching
Gadgetbridge's `ts == null` early return). Raw sleep rows carry no timestamp of their own and
are placed by slot order, exactly as in `RawSleepStream.kt`.

## Error handling

- A FIT file that fails to decode still throws from `Decoder.read()` as today; the registry
  and sync flow are unchanged.
- A message with an unresolvable timestamp or all-nil fields produces no sample (no throw) —
  matching Gadgetbridge's per-record `continue` behavior.
- Malformed `sleep_data_raw` rows (byte count != 20) yield no minute but still count toward
  the raw count, matching `FitSleepDataRaw.decodeFeatures` returning null.
- The estimator is pure and deterministic; it throws nothing. A stream too short to settle
  simply yields no estimated sessions.
- The D6 enum mapping never throws: `FitX(rawValue:)` returns `nil` for an unknown raw value,
  and the model property stays `nil` rather than dropping the whole sample.

## Security and privacy

Parsing stays fully local: no network, no new data flows, no secrets involved. FIT files
carry personal health data; the new `GarminEntities` target changes only where the models are
compiled, not where the data goes (D1: nothing new is persisted). The zero-dependency target
reduces the module graph; no privacy-relevant behavior change.

## Migrations and rollback

- D1: no `Persistence` schema change and no migration — the new data is parsed but not
  stored, and the `SyncPersistenceService` persist switch keeps its existing cases.
- R11 is a compile-time target split: rollback is a git revert of the move; no data
  migration exists or is needed because the models are not persisted in their new form.
- The Xcode project is regenerated with `make configure`; the generated
  `App/GarminSyncIos.xcodeproj` is not committed (per `AGENTS.md`).

## Compatibility

- Moved types keep their names, conformances and public API shape; only their module changes
  (`GarminCore` → `GarminEntities`), which is why every importer named above gains
  `import GarminEntities`. The nine enum-typed properties change their type from the SDK enum
  to the `GarminEntities` copy (same raw values) — importers that pattern-match on those
  properties see the `Fit`-prefixed cases. SPM consumers rebuild from source, so no
  binary-compatibility concern.
- `FITSwiftSDK` stays at 21.223.0 in `GarminCore`; `GarminEntities` adds no dependency at all
  (D7). No package dependency is added or upgraded anywhere.
- Existing parsed output is unchanged in value: the new arrays on `FitMonitoringData` /
  `FitSleepData` are additive, and existing tests keep their expectations (with enum
  expectations expressed as the `GarminEntities` copies).

## Tests

- New parser tests under `Tests/GarminCoreTests/Fit/Metrics/` and `Tests/GarminCoreTests/Fit/Sleep/`
  build synthetic FIT files. Typed messages (e.g. `max_met_data`) go through the SDK
  `Encoder` like the existing `monitoringFixture` helper; the untyped target messages go
  through the new test helper `FitTestMessageWriter`, which emits definition + data records
  with explicit global/field numbers (the SDK profile does not type them).
- Enum mapping tests: a parser test asserts that an SDK-decoded value (e.g. SDK `Sport`)
  arrives in the model as the corresponding `GarminEntities` `FitSport` case with the same
  raw value, and that an unknown raw value maps to `nil` without dropping the sample.
- R12 tests: a `load_history` message with trainingStatus 7 produces
  `FitTrainingStatusSample.status == .productive`; an unknown raw status (e.g. 99) produces
  `status == nil` (and no sample when field 9 is also absent); the paused synthesis produces
  `.paused`; a `max_met_data` message with an unknown maxMetCategory raw value produces
  `category == nil`; invalid-sentinel field values (e.g. uint8 `0xFF`) decode as absent; and
  the validity exceptions hold (recoveryMinutes 0 kept, restless count 0 kept, a metric value
  of 0 dropped, an all-nil message without a resolvable timestamp produces no sample).
- Coverage per requirement: R2 typed decode + <= 0/NaN filtering + category mapping; R3–R4,
  R6–R7, R9 field decode via the generic listener; R5 the 0-reading acceptance and the
  absent-field drop; R8 the status value, the paused (-1) synthesis on field 9, and the drop
  when field 9 is absent; R1 half-float decoding (plausible/implausible HR, movement sign),
  slot timing with default and explicit sample lengths, the raw-before-info case, the fallback
  trigger (raw-only vs real stages), and estimator determinism plus a synthetic qualifying
  night; R10 count decode and timestamp fallback to `sleep_start`.
- Existing Fit tests keep passing with `import GarminEntities` added where moved types are
  named; app-side tests (`App/GarminSyncIosTests/Data/Sync/`,
  `App/GarminSyncIosTests/Domain/UseCases/Dashboard/MyDayStatsTests.swift`) keep passing with
  the new imports and the `GarminEntities` product in `App/project.yml`.

## Documentation

`docs/architecture/fit-parsing.md` (the existing FIT parsing page, linked from
`docs/ARCHITECTURE.md`) is updated at concept level: it explains that parsed FIT models now
live in a dedicated, dependency-free `GarminEntities` library target separate from the parser
classes, and that monitoring and sleep parsing cover the additional metric messages and the
raw-sleep fallback. Because the HealthKit integration was removed from the app on main
(`92fca67`), the page's stale HealthKit export descriptions (intro, import section,
file-types section) are dropped in the same edit — the page must not describe a feature that
no longer exists. No file inventories, symbol names, message numbers or config values are
copied into `docs/`.

## Validation

- `swift build` and `swift test` (spm) — GarminCore, GarminEntities, GarminProtobuf,
  Persistence and all test targets compile and pass; `GarminEntities` builds with no
  dependencies.
- `make configure` (regenerates the Xcode project); app targets build via the Xcode MCP tools
  per `AGENTS.md` (never `xcodebuild` directly).
- `swiftformat --lint .` and `swiftlint` — clean, per `AGENTS.md`.
- `~/.vibe/gates/plan-lint.sh --plan docs/roadmaps/fit-parsing-gb-coverage-plan.md` — PASS
  (run by the orchestrator's plan-lint stage).

## Rollout

Single route, no feature flag: the change is additive parsing plus a target split. Because
D1 keeps persistence untouched, sync behavior is unchanged — newly parsed samples simply are
not stored, and previously handled messages parse exactly as before (enum values arrive as
the `GarminEntities` copies with identical raw values). The route lands as one commit on
`route/fit-parsing-gb-coverage` after build, test-gate, document, formatter and review
stages.

## Acceptance criteria

- **AC1 (R11) — `Package.swift`**: `swift package dump-package` lists the `GarminEntities`
  library product and a target declared with **no dependencies**, the package products are
  exactly `GarminCore`, `GarminProtobuf`, `Persistence` and `GarminEntities` (no
  `HealthKitExport`), and `GarminCore` lists `GarminEntities` in its dependencies; unmet when
  the product or target is absent, when the target declares any dependency (e.g.
  `FITSwiftSDK`), or when `swift build` fails on `import GarminEntities` inside
  `Sources/GarminCore/`.
- **AC2 (R11) — `Sources/GarminEntities/`**: every model type formerly under
  `Sources/GarminCore/Fit/` (all `Samples/`, `Metrics/`, `Sleep/`, `Goals/`, `Settings/`,
  `Activity/` model files and `FitParseResult.swift`) is declared in `GarminEntities` with its
  public API unchanged except the enum retyping of D6; unmet when a moved type is still
  declared in `Sources/GarminCore/` (duplicate symbol) or missing (client compile error).
- **AC3 (R11) — `Sources/GarminCore/Fit/FitParserRegistry.swift`**: the registry and the seven
  parser classes remain in `GarminCore`, compile with `import GarminEntities`, and
  `FitParserRegistry.parse` still returns `FitParseResult?`; unmet when a parser class moved
  into `GarminEntities` (violates D2) or the registry signature changed.
- **AC4 (R11) — `App/project.yml`**: the `Data` and `GarminSyncIosTests` targets declare the
  `GarminEntities` package product and `make configure` regenerates the project; unmet when
  `App/Data/Sync/SyncPersistenceService.swift` fails to compile in the regenerated project
  because Fit model types are unresolved.
- **AC5 (R11) — `App/Data/Sync/SyncPersistenceService.swift`** (and its `+DebugData`,
  `+MyDayStats` extensions, `App/Data/Sync/FitFileImportService.swift`,
  `App/Data/Repositories/GarminSyncPersistenceRepository.swift`): every App `Data` framework
  file that names a moved Fit model type imports `GarminEntities`; unmet when the app `Data`
  target fails to compile because a Fit model type is unresolved in one of those files.
- **AC6 (R11) — `Tests/GarminCoreTests/Fit/` and `App/GarminSyncIosTests/`**: the
  `GarminCoreTests` SPM target depends on `GarminEntities`, and app test files that name moved
  types (e.g. `SyncPersistenceServiceTests.swift`, `MyDayStatsTests.swift`) import it; unmet
  when `swift test` or the app test bundle fails to compile a test that names a moved model.
- **AC7 (R2) — `Sources/GarminCore/Fit/Metrics/FitMonitoringParser.swift`**: a `max_met_data`
  message (global 229) with vo2Max 42.5 produces a `FitVo2MaxSample` with vo2Max 42.5 and its
  category as the `GarminEntities` `FitMaxMetCategory` case with the same raw value; unmet
  when the sample array stays empty, the value arrives unscaled (raw 425), or the category
  property is typed as the SDK `MaxMetCategory`.
- **AC8 (R2) — `Sources/GarminCore/Fit/Metrics/FitMonitoringParser.swift`**: a `max_met_data`
  message with vo2Max 0, absent or NaN produces no `FitVo2MaxSample`; unmet when a sample
  with vo2Max <= 0 or NaN appears (Gadgetbridge `addMetric` filter).
- **AC9 (R3) — `Sources/GarminCore/Fit/Metrics/FitMonitoringParser.swift`**: a `hill_score`
  message (global 402) with fields 0/1/2/4 produces one `FitHillScoreSample` carrying
  hillScore, hillStrength, hillEndurance and level; unmet when the message is ignored (the
  generic listener does not filter `mesgNum == 402`).
- **AC10 (R4) — `Sources/GarminCore/Fit/Metrics/FitMonitoringParser.swift`**: a
  `training_readiness` message (global 369) with fields 0/1 produces a
  `FitTrainingReadinessSample`; unmet when the array stays empty.
- **AC11 (R5) — `Sources/GarminCore/Fit/Metrics/FitMonitoringParser.swift`**: a
  `metric_recovery` message (global 284) with recoveryMinutes 0 produces a
  `FitRecoveryTimeSample` with recoveryMinutes 0; unmet when the 0 reading is dropped by the
  generic <= 0 filter.
- **AC12 (R5) — `Sources/GarminCore/Fit/Metrics/FitMonitoringParser.swift`**: a
  `metric_recovery` message without recoveryMinutes produces no sample; unmet when a sample
  with nil minutes appears.
- **AC13 (R6) — `Sources/GarminCore/Fit/Metrics/FitMonitoringParser.swift`**: an
  `endurance_score` message (global 403) with fields 0/1 produces a
  `FitEnduranceScoreSample`; unmet when the array stays empty.
- **AC14 (R7) — `Sources/GarminCore/Fit/Metrics/FitMonitoringParser.swift`**: a
  `functional_metrics` message (global 356) with fields 4/7/8/9 produces one
  `FitFunctionalMetricsSample` with FTP, running threshold power, running LTHR and cycling
  LTHR; unmet when any present field is dropped while the others decode.
- **AC15 (R8) — `Sources/GarminCore/Fit/Metrics/FitMonitoringParser.swift`**: a `load_history`
  message (global 232) with trainingStatus produces a `FitTrainingStatusSample` with the raw
  value, and one with status absent but field 9 present produces a sample with status -1
  (paused); unmet when the paused record is dropped or -1 is not synthesized.
- **AC16 (R8) — `Sources/GarminCore/Fit/Metrics/FitMonitoringParser.swift`**: a `load_history`
  message with status absent and field 9 absent produces no sample; unmet when a sample
  appears.
- **AC17 (R9) — `Sources/GarminCore/Fit/Metrics/FitMonitoringParser.swift`**: a
  `dive_readiness` message (global 418) with field 2 produces a `FitDiveReadinessSample`;
  unmet when the array stays empty.
- **AC18 (R1) — `Sources/GarminCore/Fit/Sleep/FitRawSleepStream.swift`**: a `sleep_data_info`
  message (global 273) sets the stream start and step (60 s default when sampleLength is
  absent or outside 1...3600), and `sleep_data_raw` rows (global 274) decode ten
  little-endian half-floats with heart rate from index 9 kept only within 25...250 bpm and
  movement from index 8 kept only when finite and >= 0; unmet when a raw row yields no
  minute, an implausible heart rate is kept, or minute timestamps ignore the slot spacing.
- **AC19 (R1) — `Sources/GarminCore/Fit/Sleep/FitRawSleepStream.swift`**: raw rows arriving
  before any `sleep_data_info` increment the raw count but produce no minute and no slot
  advance; unmet when such a row produces a minute or shifts later slots.
- **AC20 (R1) — `Sources/GarminCore/Fit/Sleep/FitSleepParser.swift`**: estimation runs only
  when at least one raw row was seen and no `sleep_level` message reported light, deep or
  rem; unmet when estimated sessions appear for a file that reported real stages, or when a
  raw-only file yields none.
- **AC21 (R1) — `Sources/GarminCore/Fit/Sleep/FitSleepStageEstimator.swift`**: the ported
  estimator is deterministic (same minute stream gives the same sessions on every run) and
  finds a night of at least 150 sleep minutes between breaks of at least 45 minutes in a
  synthetic stream; unmet when two runs of the same input differ or a qualifying night
  yields no session.
- **AC22 (R1) — `Sources/GarminEntities/Sleep/FitEstimatedSleepSession.swift`**: estimated
  nights are `FitEstimatedSleepSession` values (onset, end, stage spans, minute counts)
  collected in `FitSleepData.estimatedSessions`, never `FitSleepSession`; unmet when an
  estimated night is represented as `FitSleepSession` (violates D4).
- **AC23 (R10) — `Sources/GarminCore/Fit/Sleep/FitSleepParser.swift`**: a
  `sleep_restless_moments` message (global 382) with restlessMomentsCount produces a
  `FitSleepRestlessMomentsSample` with the count, timestamped from field 253 or sleep_start
  (field 0); unmet when the message is ignored or the count is dropped.
- **AC24 (R11) — `Sources/GarminEntities/Samples/` and `Sources/GarminEntities/Sleep/`**: the
  new R1–R10 models (`FitVo2MaxSample`, `FitHillScoreSample`, `FitTrainingReadinessSample`,
  `FitRecoveryTimeSample`, `FitEnduranceScoreSample`, `FitFunctionalMetricsSample`,
  `FitTrainingStatusSample`, `FitDiveReadinessSample`, `FitSleepRestlessMomentsSample`,
  `FitRawSleepMinute`, `FitEstimatedSleepSession`) are declared in `GarminEntities`; unmet
  when any of them is declared in `GarminCore`.
- **AC25 (R11, D7) — `Sources/GarminEntities/`**: no file under `Sources/GarminEntities/`
  contains `import FITSwiftSDK`, and the nine enum-typed model properties
  (`FitActivityData.sports`, `FitWorkoutSession.sport`/`subSport`, `FitGoalSample.sport`/
  `subSport`/`recurrence`, `FitActivityEvent.event`/`eventType`, `FitUserProfileSample.gender`,
  `FitSpo2Sample.mode`, `FitSleepDisruption.severity`, `FitVo2MaxSample.category`) are typed
  with the `GarminEntities` `Fit`-prefixed copies; unmet when any SDK import or SDK-typed
  property remains in the target (it cannot compile there anyway, since the target has no
  dependencies).
- **AC26 (R12, D9) — `Sources/GarminEntities/Types/FitProfileEnums.swift`**: `FitTrainingStatus`
  is declared with the GB `TrainingStatus` cases (paused = -1, noStatus = 0, detraining = 1,
  unproductive = 2, overreaching = 3, maintaining = 4, recovery = 5, peaking = 6, productive =
  7, strained = 8) and `FitTrainingStatusSample.status` is typed `FitTrainingStatus?`; unmet
  when the status property is a raw `Int?` or the enum is missing.
- **AC27 (R12) — `Sources/GarminCore/Fit/Metrics/FitMonitoringParser.swift`**: a `load_history`
  message (global 232) with trainingStatus 7 produces `status == .productive`, an unknown raw
  status (e.g. 99) produces `status == nil` (and no sample when field 9 is also absent), and
  the paused synthesis (status absent, field 9 present) produces `.paused`; unmet when a known
  value maps to the wrong case, an unknown raw value leaks through as a non-nil raw integer,
  or the paused record no longer synthesizes `.paused`.
- **AC28 (R12) — `Sources/GarminCore/Fit/Metrics/FitMonitoringParser.swift`**: validity
  filtering holds per field with the documented exceptions — a hill_score value of 0 is stored
  as `nil` while its siblings survive, recoveryMinutes 0 is kept, a restlessMomentsCount of 0
  is kept, an invalid-sentinel field value (e.g. uint8 `0xFF`) decodes as absent, and a message
  whose fields are all `nil` with no resolvable timestamp produces no sample; unmet when any
  of these behaviors differs.
- **AC29 (R12, D9) — `Sources/GarminEntities/Samples/FitVo2MaxSample.swift`**: the category
  property is `FitMaxMetCategory?` and an unknown raw category value maps to `nil`; unmet when
  the property is typed as the SDK `MaxMetCategory` or an unknown raw value leaks through.
