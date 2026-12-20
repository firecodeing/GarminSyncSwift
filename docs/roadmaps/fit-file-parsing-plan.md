# Plan

**Feature: Parse Garmin FIT file types into local SwiftData models**

Status: planning complete. Date: 2026-12-20.

## Confirmed decisions

1. All parsing goes through the official `garmin/fit-swift-sdk` (FITSwiftSDK, pinned 21.223.0).
2. **Only typed parsers** — file types whose FIT messages have typed classes in the SDK. File types requiring generic capture (ECG, glucose, proprietary metrics) are skipped for now.
3. All parsed data is persisted to SwiftData models in the `Persistence` package. No HealthKit export for new data types.
4. Test fixtures: Gadgetbridge FIT fixtures and the user's own watch captures.

## In Scope (SDK typed messages available)

| GarminFileType | FIT Messages (typed in SDK) | Parser | SwiftData Models | Phase |
|---|---|---|---|---|
| `.activity` | Record(20), Session(18), Lap(19), Sport(12), Event(21), TimeInZone(216) | `FitActivityParser` (new) | `Workout` (ext), `ActivityRecord` (new), `WorkoutLap` (new) | P1 |
| `.monitor`, `.monitorA`, `.monitorDaily`, `.metrics`, `.device58`, `.summary`, `.totals` | Monitoring(55), MonitoringHrData(211), MonitoringInfo(103), StressLevel(227), Spo2Data(269), RespirationRate(297), HrvValue(371), BeatIntervals(290), Hr(132), Battery(104) | `FitMonitoringParser` (extended) | `ActivitySample` (ext), `StressSample`, `BodyBatterySample`, `Spo2Sample`, `RespirationRateSample`, `HrvSample`, `RestingHeartRateEntry`, `RestingMetabolicRateEntry` (new) | P2 |
| `.sleep`, `.slpDisr` | SleepLevel(275), Event(21), SleepAssessment(346), NapEvent(412), SleepDisruptionSeverityPeriod(470), SleepDisruptionOvernightSeverity(471) | `FitSleepParser` (extended) | `SleepSession` (ext), `SleepAssessmentEntry`, `NapEntry`, `SleepDisruptionEntry` (new) | P3 |
| `.hrvStatus` | HrvStatusSummary(370), HrvValue(371), BeatIntervals(290) | `FitHrvParser` (new) | `HrvSummaryEntry`, `HrvSample` | P4 |
| `.weight` | WeightScale(30) | `FitVitalsParser` (new) | `WeightEntry` (new) | P5 |
| `.bloodPressure` | BloodPressure(51) | `FitVitalsParser` (new) | `BloodPressureEntry` (new) | P5 |

## Out of Scope (skipped for now)

These file types require messages not typed in the FITSwiftSDK (94 messages total). They would need generic `Mesg` capture plus a ported field dictionary — deferred:

- **`.ecg`** — ECG_SUMMARY(336), ECG_RAW_SAMPLE(337), ECG_SMOOTH_SAMPLE(338) not typed
- **`.glucose`** — no typed message, no dictionary entry
- **Proprietary metrics** — TRAINING_LOAD(378), TRAINING_READINESS(369), HILL_SCORE(402), ENDURANCE_SCORE(403), RACE_PREDICTION(339), DAILY_SLEEP(384), SLEEP_SUMMARY(411), SOLAR_CHARGE(318), and ~80 others
- **Non-FIT files** — `.deviceXml`, `.prg`, `.ulfLogs`, `.kpi`, etc. (raw retention deferred)

## New SwiftData Models (Persistence package)

| Model | Key Fields | Phase |
|---|---|---|
| `ActivityRecord` | timestamp, heartRate, cadence, distance, speed, power, altitude, temperature, latitude, longitude, workout relationship | P1 |
| `WorkoutLap` | startTime, duration, distance, average/max heart rate, workout relationship | P1 |
| `StressSample` | timestamp, stress value, stress time | P2 |
| `BodyBatterySample` | timestamp, level (from StressLevel field 3) | P2 |
| `Spo2Sample` | timestamp, reading, confidence, mode | P2 |
| `RespirationRateSample` | timestamp, rate | P2 |
| `HrvSample` | timestamp, value (ms) | P2/P4 |
| `RestingHeartRateEntry` | date, restingHR, currentDayRestingHR | P2 |
| `RestingMetabolicRateEntry` | date, RMR | P2 |
| `SleepAssessmentEntry` | date + sub-scores (overall, deep, light, rem, awake, duration, quality, recovery) | P3 |
| `NapEntry` | start, end | P3 |
| `SleepDisruptionEntry` | date, severity period data | P3 |
| `HrvSummaryEntry` | date, weeklyAverage, lastNightAverage, baseline bounds | P4 |
| `WeightEntry` | date, weight, percentFat, bmi, muscle/bone mass | P5 |
| `BloodPressureEntry` | date, systolic, diastolic, MAP, heartRate | P5 |

`Workout` and `SleepSession` are extended in place (new optional attributes), not replaced.

## New GarminCore Types

| Type | Purpose | Phase |
|---|---|---|
| `FitParserRegistry` | `GarminFileType` → parser factories; wiring in `GarminFileSyncService` | P1 |
| `FitActivityParser` | typed listeners for Record/Session/Lap/Sport/Event/TimeInZone | P1 |
| `FitHrvParser` | typed listeners for HrvStatusSummary/HrvValue/BeatIntervals | P4 |
| `FitVitalsParser` | typed listeners for WeightScale/BloodPressure | P5 |
| Domain structs (`FitActivityRecord`, `FitStressSample`, etc.) | parser output DTOs, SwiftData-free | per phase |
| Extensions to `FitMonitoringParser` / `FitSleepParser` | additional typed listeners | P2, P3 |

## Phases

| Phase | Content | Depends on | Complexity |
|---|---|---|---|
| P1 | Activities/workouts: `FitActivityParser`, `FitParserRegistry`, `ActivityRecord`/`WorkoutLap`, SwiftData schema migration | — | M–L |
| P2 | Monitoring enrichment: extend `FitMonitoringParser` (stress, body battery, SpO2, respiration, HRV, battery); persist resting HR/RMR (currently parsed but dropped) | P1 | M |
| P3 | Sleep enhancements: `SleepAssessment`, naps, sleep disruption; extend `SleepSession` | P2 | M |
| P4 | HRV: `FitHrvParser` for `.hrvStatus` files | P3 | S–M |
| P5 | Vitals: `FitVitalsParser` for `.weight` and `.bloodPressure` | P4 | S |

## SwiftData Schema Migration

Adding `@Model` classes requires a versioned schema (`SchemaMigrationPlan`) in `Persistence`. `SyncPersistenceService` builds the container from the versioned schema. Rollback preserves existing Device/ActivitySample/Workout/SleepSession/PaiScore data.

## Tests

- Fixtures: Gadgetbridge `.fit` files + user's watch captures
- New tests: `FitActivityParserTests`, `FitHrvParserTests`, `FitVitalsParserTests`, extensions to `FitMonitoringParserTests` / `FitSleepParserTests`
- Parser tests must run on Linux CI (`swift test`)
- `Tests/PersistenceTests/`: model relationship tests for new models (iOS-only, guarded)

## Acceptance Criteria

- `GarminFileSyncService` routes every downloaded FIT file through `FitParserRegistry`; files with no typed parser are marked synced without parsing (bytes discarded — acceptable for now)
- `FitActivityParser` parses a fixture activity file into one `Workout` plus one `ActivityRecord` per `RecordMesg`
- `FitActivityParser` produces one `Workout` per `SessionMesg` in a multi-session fixture
- `FitMonitoringParser` persists `StressLevelMesg` field 3 (`body_energy`) as `BodyBatterySample`
- `SyncPersistenceService` persists `FitRestingHeartRateSample` and `FitRestingMetabolicRateSample` output (currently dropped)
- `FitSleepParser` persists `SleepAssessmentMesg` sub-scores as `SleepAssessmentEntry`
- Schema migration launches without data loss of existing rows
- A FIT parse failure leaves the item un-synced for retry on the next sync
- New `Persistence` models keep `#if canImport(SwiftData)` and `@available(iOS 17, macOS 14, *)` guards
- New `GarminCore` parser tests pass under `swift test` on Linux

## Owning Paths

| Path | Contents |
|---|---|
| `Sources/GarminCore/` | `FitParserRegistry.swift`, `FitActivityParser.swift`, `FitHrvParser.swift`, `FitVitalsParser.swift`, extended `FitMonitoringParser.swift` / `FitSleepParser.swift`, domain structs |
| `Sources/Persistence/` | new `@Model` classes, versioned schema + migration plan |
| `App/GarminSyncIos/Data/` | `GarminFileSyncService.swift`, `SyncPersistenceService.swift` |
| `Tests/GarminCoreTests/`, `Tests/PersistenceTests/` | parser tests and fixtures |
