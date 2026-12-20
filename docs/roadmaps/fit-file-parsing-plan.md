# Plan

**Feature: Parse all Garmin FIT file types into local SwiftData models**

Status: planning complete, pending Phase 0 verification spike. Date: 2026-12-20.
Scope: communicator v2 file sync (existing) + FIT parsing/persistence expansion. This document is a plan only; no implementation has been done.

## Confirmed decisions (from user interview, 2026-12-20)

1. All parsing goes through the official `garmin/fit-swift-sdk` (FITSwiftSDK, pinned 21.223.0 — verified this is the latest release; repo HEAD equals tag 21.223.0). No custom FIT codec is written.
2. Typed parsers are used where the SDK has a typed message class; a single generic capture parser (plain `MesgListener`) covers every message the SDK does not type, backed by a ported field dictionary.
3. All parsed data is persisted to SwiftData models in the `Persistence` package. **No HealthKit export for new data types** (existing HealthKit export for workouts/HR/steps/distance/sleep stays as-is).
4. Priority order P1 → P6 as proposed: P1 activities/workouts, P2 monitoring enrichment, P3 sleep enhancements, P4 HRV + ECG, P5 weight/blood pressure/glucose, P6 proprietary metrics.
5. Test fixtures: Gadgetbridge FIT fixtures **and** the user's own watch captures.
6. This plan is written to `docs/roadmaps/fit-file-parsing-plan.md`.

## FITSwiftSDK capability investigation (fit-swift-sdk 21.223.0)

Source inspected: `.build/checkouts/fit-swift-sdk` at revision `ba19a8a` (the pinned revision in `Package.resolved`).

### Q1 — All 128 typed message classes available

The SDK generates one `XxxMesg` class + `XxxMesgListener` protocol per message in `Sources/FITSwiftSDK/Profile/Mesgs/`. Global message numbers come from `Profile/Types/MesgNum.swift`:

| # | Global msg | Class | # | Global msg | Class |
|---|---|---|---|---|---|
| 1 | 0 | FileIdMesg | 65 | 207 | DeveloperDataIdMesg |
| 2 | 1 | CapabilitiesMesg | 66 | 208 | MagnetometerDataMesg |
| 3 | 2 | DeviceSettingsMesg | 67 | 209 | BarometerDataMesg |
| 4 | 3 | UserProfileMesg | 68 | 210 | OneDSensorCalibrationMesg |
| 5 | 4 | HrmProfileMesg | 69 | 211 | MonitoringHrDataMesg |
| 6 | 5 | SdmProfileMesg | 70 | 216 | TimeInZoneMesg |
| 7 | 6 | BikeProfileMesg | 71 | 225 | SetMesg |
| 8 | 7 | ZonesTargetMesg | 72 | 227 | StressLevelMesg |
| 9 | 8 | HrZoneMesg | 73 | 229 | MaxMetDataMesg |
| 10 | 9 | PowerZoneMesg | 74 | 258 | DiveSettingsMesg |
| 11 | 10 | MetZoneMesg | 75 | 259 | DiveGasMesg |
| 12 | 12 | SportMesg | 76 | 262 | DiveAlarmMesg |
| 13 | 13 | TrainingSettingsMesg | 77 | 264 | ExerciseTitleMesg |
| 14 | 15 | GoalMesg | 78 | 268 | DiveSummaryMesg |
| 15 | 18 | SessionMesg | 79 | 269 | Spo2DataMesg |
| 16 | 19 | LapMesg | 80 | 275 | SleepLevelMesg |
| 17 | 20 | RecordMesg | 81 | 285 | JumpMesg |
| 18 | 21 | EventMesg | 82 | 289 | AadAccelFeaturesMesg |
| 19 | 23 | DeviceInfoMesg | 83 | 290 | BeatIntervalsMesg |
| 20 | 26 | WorkoutMesg | 84 | 297 | RespirationRateMesg |
| 21 | 27 | WorkoutStepMesg | 85 | 302 | HsaAccelerometerDataMesg |
| 22 | 28 | ScheduleMesg | 86 | 304 | HsaStepDataMesg |
| 23 | 30 | WeightScaleMesg | 87 | 305 | HsaSpo2DataMesg |
| 24 | 31 | CourseMesg | 88 | 306 | HsaStressDataMesg |
| 25 | 32 | CoursePointMesg | 89 | 307 | HsaRespirationDataMesg |
| 26 | 33 | TotalsMesg | 90 | 308 | HsaHeartRateDataMesg |
| 27 | 34 | ActivityMesg | 91 | 312 | SplitMesg |
| 28 | 35 | SoftwareMesg | 92 | 313 | SplitSummaryMesg |
| 29 | 37 | FileCapabilitiesMesg | 93 | 314 | HsaBodyBatteryDataMesg |
| 30 | 38 | MesgCapabilitiesMesg | 94 | 315 | HsaEventMesg |
| 31 | 39 | FieldCapabilitiesMesg | 95 | 317 | ClimbProMesg |
| 32 | 49 | FileCreatorMesg | 96 | 319 | TankUpdateMesg |
| 33 | 51 | BloodPressureMesg | 97 | 323 | TankSummaryMesg |
| 34 | 53 | SpeedZoneMesg | 98 | 346 | SleepAssessmentMesg |
| 35 | 55 | MonitoringMesg | 99 | 364 | TsbSonarMessageEventMesg |
| 36 | 72 | TrainingFileMesg | 100 | 365 | TsbSettingsMesg |
| 37 | 78 | HrvMesg | 101 | 366 | TsbDiverConfigMesg |
| 38 | 80 | AntRxMesg | 102 | 370 | HrvStatusSummaryMesg |
| 39 | 81 | AntTxMesg | 103 | 371 | HrvValueMesg |
| 40 | 82 | AntChannelIdMesg | 104 | 372 | RawBbiMesg |
| 41 | 101 | LengthMesg | 105 | 375 | DeviceAuxBatteryInfoMesg |
| 42 | 103 | MonitoringInfoMesg | 106 | 376 | HsaGyroscopeDataMesg |
| 43 | 104 | BatteryMesg | 107 | 387 | ChronoShotSessionMesg |
| 44 | 105 | PadMesg | 108 | 388 | ChronoShotDataMesg |
| 45 | 106 | SlaveDeviceMesg | 109 | 389 | HsaConfigurationDataMesg |
| 46 | 127 | ConnectivityMesg | 110 | 393 | DiveApneaAlarmMesg |
| 47 | 128 | WeatherConditionsMesg | 111 | 398 | SkinTempOvernightMesg |
| 48 | 129 | WeatherAlertMesg | 112 | 409 | HsaWristTemperatureDataMesg |
| 49 | 131 | CadenceZoneMesg | 113 | 412 | NapEventMesg |
| 50 | 132 | HrMesg | 114 | 470 | SleepDisruptionSeverityPeriodMesg |
| 51 | 142 | SegmentLapMesg | 115 | 471 | SleepDisruptionOvernightSeverityMesg |
| 52 | 145 | MemoGlobMesg | 116 | 200 | ExdScreenConfigurationMesg |
| 53 | 148 | SegmentIdMesg | 117 | 201 | ExdDataFieldConfigurationMesg |
| 54 | 149 | SegmentLeaderboardEntryMesg | 118 | 202 | ExdDataConceptConfigurationMesg |
| 55 | 150 | SegmentPointMesg | 119 | 206 | FieldDescriptionMesg |
| 56 | 151 | SegmentFileMesg | 120 | 164 | GyroscopeDataMesg |
| 57 | 158 | WorkoutSessionMesg | 121 | 165 | AccelerometerDataMesg |
| 58 | 159 | WatchfaceSettingsMesg | 122 | 167 | ThreeDSensorCalibrationMesg |
| 59 | 160 | GpsMetadataMesg | 123 | 169 | VideoFrameMesg |
| 60 | 161 | CameraEventMesg | 124 | 174 | ObdiiDataMesg |
| 61 | 162 | TimestampCorrelationMesg | 125 | 177 | NmeaSentenceMesg |
| 62 | 178 | AviationAttitudeMesg | 126 | 184 | VideoMesg |
| 63 | 185 | VideoTitleMesg | 127 | 186 | VideoDescriptionMesg |
| 64 | 187 | VideoClipMesg | 128 | 188 | OhrSettingsMesg |

(Rows 116–128 are listed out of numeric order above only for layout; the complete set is 128 classes covering global message numbers 0–471.)

### Q2 — Unknown-Mesg generic field capture: verified working

Three code paths in the SDK confirm generic capture of messages with **no typed class**:

1. `Decoder.decodeMessage()` (Decoder.swift) calls `Factory.createMesg(mesgNum:)`; for unknown global numbers `Profile/Factory.swift` returns `createDefaultMesg(mesgName: "unknown", mesgNum:)` — a plain `Mesg`.
2. `Mesg.read()` (Mesg.swift) iterates the field definitions **stored in the FIT file itself** and, for fields missing from the profile, creates `Factory.createDefaultField(fieldNum:baseType:)` (scale 1, offset 0, name "unknown"). Every field present in the file's message definition is therefore decoded to a raw value, typed message or not.
3. `MesgBroadcaster.onMesg()` (MesgBroadcaster.swift line 1438) first forwards **every** message to listeners registered via `addListener(_ listener: MesgListener)` (line 148) — a catch-all — before dispatching typed listeners. A parser that conforms to the plain `MesgListener` protocol therefore receives all messages, typed and unknown, with `mesgNum`, `name`, and field access via `getFields()` / `getFieldValue(fieldNum:)`.

Conclusion: **generic field-level capture of any FIT message works with the SDK unmodified.** What generic capture does *not* provide by itself is semantics (field names, scale, offset, units, enums) for messages outside the typed profile — that is supplied by the ported dictionary (below).

### Q3 — The 94-message gap: generic capture vs truly unparseable

Gadgetbridge's `FitCodeGenerator/src/main/resources/fit_profile.json` defines 219 FIT messages. Diffing by global message number against the SDK's 128 typed classes: **125 messages exist in both; 94 exist only in the Gadgetbridge profile; 3 SDK-only TSB diver messages (364–366) have no Gadgetbridge counterpart.**

All 94 are **decodable via generic capture** (raw field values, per Q2) and gain full semantics once the Gadgetbridge `fit_profile.json` field dictionary (which carries name/scale/offset/UOM for every field of all 219 messages) is ported into `GarminCore`. The complete 94:

| Global | Message | Global | Message | Global | Message |
|---|---|---|---|---|---|
| 14 | DATA_SCREEN | 232 | LOAD_HISTORY | 369 | TRAINING_READINESS |
| 16 | ALERT | 241 | METRICS_TIME | 373 | MORNING_REPORT |
| 17 | RANGE_ALERT | 243 | MUSIC_INFO | 378 | TRAINING_LOAD |
| 22 | DEVICE_USED | 261 | NAVIGATION_EVENT | 379 | SLEEP_SCHEDULE |
| 29 | LOCATION | 266 | AUDIO_PROMPTS | 382 | SLEEP_RESTLESS_MOMENTS |
| 70 | MAP_LAYER | 273 | SLEEP_DATA_INFO | 384 | DAILY_SLEEP |
| 71 | ROUTING | 274 | SLEEP_DATA_RAW | 392 | JET_LAG_CONFIGURATION |
| 79 | USER_METRICS | 276 | END_OF_FILE | 394 | CPE_STATUS |
| 89 | OPEN_WATER_EVENT | 279 | MONITORING_ALTITUDE | 397 | SKIN_TEMP_RAW |
| 113 | BEST_EFFORT | 281 | ACCLIMATIZATION | 401 | HRV_STATS |
| 114 | PERSONAL_RECORD | 282 | DAILY_ALTITUDE | 402 | HILL_SCORE |
| 138 | FILES | 284 | METRIC_RECOVERY | 403 | ENDURANCE_SCORE |
| 140 | PHYSIOLOGICAL_METRICS | 288 | ENVIRONMENT | 404 | ENDURANCE_CONTRIBUTOR |
| 141 | EPO_STATUS | 294 | TRAINING_BALANCE_RESULTS | 410 | SLEEP_DEMAND |
| 143 | MULTISPORT_SETTINGS | 309 | MTB_CX | 411 | SLEEP_SUMMARY |
| 144 | MULTISPORT_ACTIVITY | 310 | RACE | 415 | DEVICE_SETTINGS_2 |
| 147 | SENSOR_SETTINGS | 311 | SPLIT_TIME | 418 | DIVE_READINESS |
| 152 | METRONOME | 318 | SOLAR_CHARGE | 423 | TIME_ZONE |
| 170 | CONNECT_IQ_FIELD | 321 | POWER_MODE | 424 | SUBWAVE_MESSAGE |
| 173 | CLUBS | 326 | GPS_EVENT | 428 | WORKOUT_SCHEDULE |
| 189 | WAYPOINT_HANDLING | 329 | GNSS_INITIALIZATION | 430 | MAX_HR |
| 190 | GOLF_COURSE | 336 | ECG_SUMMARY | 431 | HR_MINIMUM |
| 191 | GOLF_STATS | 337 | ECG_RAW_SAMPLE | 436 | EVENING_REPORT |
| 192 | SCORE | 338 | ECG_SMOOTH_SAMPLE | 464 | TRUE_UP_BODY_BATTERY |
| 193 | HOLE | 339 | RACE_PREDICTION | 467 | RECORD_HIGH_RES |
| 194 | SHOT | 352 | POWER_GUIDE | 493 | METRIC_SUMMARY |
| 195 | INCIDENT_DETECTION | 353 | POWER_GUIDE_SPLIT | 521 | SLEEP_INSIGHT |
| 198 | TRUE_UP | 354 | HOT_KEYS | 526 | GEAR_ITEM |
| 203 | BIKE_RADAR_PROFILE | 356 | FUNCTIONAL_METRICS | 527 | GEAR_COLLECTION |
| 217 | SETTINGS_CHANGELOG | 357 | TRUE_UP_RECOVERY | | |
| 222 | ALARM_SETTINGS | 358 | RACE_EVENT | | |
| 228 | MANUAL_STRESS | 368 | TRUE_UP_MOVEMENT | | |
| 231 | NAVIGATION_ALERT | | | | |

**Truly cannot be parsed by the SDK, two categories only:**

1. **Records with a compressed-timestamp header (record header bit 7 set, mask 0x80).** `Decoder.decodeNextRecord()` routes these to `decodeCompressedTimestampDataMessage()`, which **throws `unexpectedCompressedTimestampHeaderFound`**, aborting the entire file parse. Gadgetbridge implements this header fully (`RecordHeader.java`, `FitFile.java` reference-timestamp rollover algorithm), which means real watch files can contain them. None of the available synthetic fixtures use them, so this is unverified against real captures — it is the Phase 0 gate (see Risks).
2. **Messages with no dictionary entry** (e.g. glucose-file content: neither the SDK nor Gadgetbridge's profile defines a glucose message). These decode as raw generic messages but get no semantic model — raw capture only.

### Q4 — Revised plan maximizing FITSwiftSDK usage

No custom FIT codec. Three parser tiers, all built on FITSwiftSDK:

1. **Tier 1 — typed parsers** for the 125 messages present in both profiles (Record, Session, Lap, Monitoring, SleepLevel, StressLevel, Spo2Data, WeightScale, BloodPressure, HrvStatusSummary, …).
2. **Tier 2 — generic capture** (`FitGenericCaptureParser`, a plain `MesgListener` on the `MesgBroadcaster`) for every other message, interpreted through `FitProfileDictionary` (ported subset of Gadgetbridge's `fit_profile.json`: message number → name, field number → name/scale/offset/UOM).
3. **Tier 3 — raw retention** for non-FIT downloads (DEVICE_XML, PRG, logs): bytes written to the app files directory, no parsing.

Additional SDK nuance found: typed classes expose only a subset of fields (e.g. `StressLevelMesg` types only fields 0–1, but Gadgetbridge's profile has `average_stress` (2) and `body_energy` (3)). Because `Mesg.read()` captures **all** fields from the file definition, typed parsers read such extra fields generically via `getFieldValue(fieldNum:)` — no dictionary needed for raw values, dictionary only for names/units.

## Architecture and control flow

### Parser registry

`GarminFileSyncService.processDownloadedFile` currently hard-codes `if fileType == .monitorA/.monitorDaily/.monitor … else if .sleep …` and **marks every other downloaded file synced without parsing** (bytes discarded). The plan replaces this with:

1. `FitParserRegistry` (GarminCore): maps `GarminFileType` → ordered list of parser factories. Parsers are **message-driven, not file-type-driven** (same model as Gadgetbridge's `FitImporter`): the file type selects which parsers run; within a file, each parser claims the FIT messages it types.
2. One decode pass per FIT file: `Decoder` + `MesgBroadcaster`; typed listeners per Tier-1 parser plus one `FitGenericCaptureParser` catch-all listener. The capture parser receives the set of global message numbers already claimed by typed parsers for that file and stores only unclaimed messages.
3. Each parser produces GarminCore domain structs (e.g. `FitActivityRecord`, `FitStressSample`); `SyncPersistenceService` (app) converts them to SwiftData models and saves. Parsers stay free of SwiftData imports so `GarminCore` keeps compiling on Linux.
4. Non-FIT file types bypass parsing: bytes are written to the app files directory (Tier 3) before `markItemSynced`.
5. Failure semantics (unchanged from current monitor/sleep behavior): a parse failure emits `.failed` and **does not** mark the item synced, so the file is re-pulled on the next sync. A successful parse (or raw retention) marks it synced.

### State transitions per downloaded file

`discovered → downloaded → parsed(persisted or raw-retained) → markedSynced`; on parse failure: `downloaded → failed` (item stays un-synced, retried next sync). No new persistent states are introduced.

## Mapping: GarminFileType → FIT messages → parser → SwiftData model

| GarminFileType | FIT messages (global #) | Parser (GarminCore) | SwiftData model (Persistence) | Phase |
|---|---|---|---|---|
| `.activity` | FileId(0), Record(20), Session(18), Lap(19), Sport(12), Event(21), TimeInZone(216); PhysiologicalMetrics(140) via generic | `FitActivityParser` (new) | `Workout` (ext), `ActivityRecord` (new), `WorkoutLap` (new) | P1 |
| `.monitor`, `.monitorA`, `.monitorDaily`, `.metrics`, `.device58`, `.summary`, `.totals` | Monitoring(55), MonitoringHrData(211), MonitoringInfo(103), StressLevel(227), Spo2Data(269), RespirationRate(297), HrvValue(371), BeatIntervals(290), SkinTempOvernight(398), Hr(132), Battery(104), HsaBodyBatteryData(314) | `FitMonitoringParser` (extended) | `ActivitySample` (ext), `StressSample`, `BodyBatterySample`, `Spo2Sample`, `RespirationRateSample`, `HrvSample`, `SkinTemperatureSample`, `RestingHeartRateEntry`, `RestingMetabolicRateEntry` (new) | P2 |
| `.sleep`, `.slpDisr` | SleepLevel(275), Event(21), SleepAssessment(346), NapEvent(412), SleepDisruptionSeverityPeriod(470), SleepDisruptionOvernightSeverity(471), HrvStatusSummary(370) | `FitSleepParser` (extended) | `SleepSession` (ext), `SleepAssessmentEntry`, `NapEntry`, `SleepDisruptionEntry` (new) | P3 |
| `.hrvStatus` | HrvStatusSummary(370), HrvValue(371), BeatIntervals(290) | `FitHrvParser` (new) | `HrvSummaryEntry`, `HrvSample` | P4 |
| `.ecg` | ECG_SUMMARY(336), ECG_RAW_SAMPLE(337), ECG_SMOOTH_SAMPLE(338) — **not typed** | `FitGenericCaptureParser` + dictionary | `EcgSummaryEntry` (new); raw ECG samples → files directory only (storage bound) | P4 |
| `.weight` | WeightScale(30) | `FitVitalsParser` (new) | `WeightEntry` (new) | P5 |
| `.bloodPressure` | BloodPressure(51) | `FitVitalsParser` (new) | `BloodPressureEntry` (new) | P5 |
| `.glucose` | no typed message, no dictionary entry | `FitGenericCaptureParser` (raw only) | `CapturedFitMessage` (raw row); semantic model blocked on dictionary gap | P5 |
| `.workouts`, `.courses`, `.schedules`, `.segmentList`, `.score`, `.golf`, `.geoCache`-style types | Workout(26), Course(31), CoursePoint(32), SegmentFile(151) are typed but out of P1–P6 scope | `FitGenericCaptureParser` | `CapturedFitMessage` (raw row) | backlog |
| all remaining `.fitType16…99` FIT types | any message | `FitGenericCaptureParser` | `CapturedFitMessage` (raw row) | cross-cutting |
| non-FIT: `.deviceXml`, `.prg`, `.ulfLogs`, `.kpi`, `.errorShutdownReports`, `.iqErrorReports`, `.golfScorecard` (XML) | n/a | none | raw bytes in app files directory | cross-cutting |

## New SwiftData models (Persistence package)

All new models follow the existing pattern: `#if canImport(SwiftData)` guard, `@available(iOS 17, macOS 14, *)`, `@Model` class, `@Relationship device: Device?`, one public type per file with license header.

| Model | Key fields | Phase |
|---|---|---|
| `ActivityRecord` | timestamp, heartRate, cadence, distance, speed, power, altitude, temperature, latitude, longitude, workout relationship | P1 |
| `WorkoutLap` | startTime, duration, distance, average/desktop heart rate, workout relationship | P1 |
| `StressSample` | timestamp, stress value, stress time | P2 |
| `BodyBatterySample` | timestamp, level (from StressLevel field 3 `body_energy` and HsaBodyBatteryData(314)) | P2 |
| `Spo2Sample` | timestamp, reading, confidence, mode | P2 |
| `RespirationRateSample` | timestamp, rate | P2 |
| `HrvSample` | timestamp, value (ms) | P2/P4 |
| `SkinTemperatureSample` | timestamp, nightly value, deviations | P2 |
| `RestingHeartRateEntry` | date, restingHR, currentDayRestingHR | P2 |
| `RestingMetabolicRateEntry` | date, RMR | P2 |
| `SleepAssessmentEntry` | date + 12 sub-scores (overall, deep, light, rem, awake, duration, quality, recovery, restlessness, awakenings, interruptions, avg stress) | P3 |
| `NapEntry` | start, end | P3 |
| `SleepDisruptionEntry` | date, severity period data | P3 |
| `HrvSummaryEntry` | date, weeklyAverage, lastNightAverage, 5-min high, baseline low/balanced bounds | P4 |
| `EcgSummaryEntry` | date, categorization, sample rates, average HR, RMSSD (via dictionary) | P4 |
| `WeightEntry` | date, weight, percentFat, bmi, muscle/bone mass | P5 |
| `BloodPressureEntry` | date, systolic, diastolic, MAP, heartRate | P5 |
| `CapturedFitMessage` | device, fileType, globalMsgNum, msgName, timestamp?, raw fields (JSON) | cross-cutting |
| P6 semantic models | `TrainingLoadEntry`, `TrainingReadinessEntry`, `HillScoreEntry`, `EnduranceScoreEntry`, `RacePredictionEntry`, `DailySleepEntry`, `SleepSummaryEntry`, `MetricSummaryEntry`, … (built from generic capture + dictionary) | P6 |

`Workout` and `SleepSession` are extended in place (new optional attributes), not replaced.

## New GarminCore types

| Type | Purpose | Phase |
|---|---|---|
| `FitParserRegistry` | `GarminFileType` → parser factories; claimed-message bookkeeping per file | P1 |
| `FitActivityParser` | typed listeners for Record/Session/Lap/Sport/Event/TimeInZone → `FitActivityRecord`/`FitWorkoutSession` structs (multi-session support) | P1 |
| `FitGenericCaptureParser` | plain `MesgListener` catch-all; stores unclaimed messages as raw field maps | P4 (needed for ECG), grows in P6 |
| `FitProfileDictionary` | ported `fit_profile.json` subset: msg num → name; field num → name/scale/offset/UOM; seed with P2–P5 needs, full 219-message port in P6 | P2 (seed) → P6 (full) |
| `FitHrvParser`, `FitVitalsParser` | typed parsers for HRV status and weight/blood pressure | P4, P5 |
| `FitActivityRecord`, `FitStressSample`, … (domain structs) | parser output DTOs, SwiftData-free | per phase |
| Extensions to `FitMonitoringParser` / `FitSleepParser` | additional typed listeners + generic field reads (e.g. StressLevel field 3) | P2, P3 |

## Phases, dependencies, complexity

| Phase | Content | Depends on | Complexity |
|---|---|---|---|
| P0 | Verification spike: decode the user's real watch captures (activity, monitoring, sleep) with the unmodified SDK; scan record headers for compressed timestamps (0x80); record the outcome | user captures (Q5) | S — gate for P1 |
| P1 | Activities/workouts: `FitActivityParser`, `FitParserRegistry`, `ActivityRecord`/`WorkoutLap`, registry wiring in `GarminFileSyncService`, SwiftData schema migration | P0 pass | M–L (multi-session sessions, compressed-timestamp risk) |
| P2 | Monitoring enrichment: extend `FitMonitoringParser` (stress, body battery, SpO2, respiration, HRV, skin temp, battery) + persist resting HR/RMR (currently parsed but dropped by `SyncPersistenceService`); seed `FitProfileDictionary` | P1 | M |
| P3 | Sleep enhancements: `SleepAssessment`, naps, sleep disruption, HRV-in-sleep; extend `SleepSession` | P2 | M |
| P4 | HRV + ECG: `FitHrvParser` (typed) + `FitGenericCaptureParser` (first full version) + `EcgSummaryEntry` via dictionary | P3 | M |
| P5 | Vitals: `FitVitalsParser` (WeightScale, BloodPressure typed); glucose raw-only (documented gap) | P4 | S–M |
| P6 | Proprietary metrics: full `FitProfileDictionary` port (219 messages) + P6 semantic models from generic capture (training load/readiness, hill/endurance score, race prediction, daily sleep, sleep summary, …) | P4 (generic capture) | M–L (dictionary port is mechanical bulk) |
| Cross-cutting | `CapturedFitMessage` raw store, Tier-3 raw file retention, schema migrations, docs update | P1 | S |

## Migrations, rollback, compatibility

1. **SwiftData schema evolution:** adding `@Model` classes to the existing container requires an explicit migration. Plan: introduce a versioned schema (`SchemaMigrationPlan`) in `Persistence` with a custom migration that adds new entities; `SyncPersistenceService` builds the container from the versioned schema. Rollback = restore the previous schema version (SwiftData keeps the old store compatible) — new-model rows are dropped, existing Device/ActivitySample/Workout/SleepSession/PaiScore data is preserved.
2. **Compatibility:** all new Persistence models keep the `#if canImport(SwiftData)` + `@available(iOS 17, macOS 14, *)` guards so the module compiles empty on Linux and older targets (CI runs `swift build`/`swift test` on Linux). New GarminCore parsers are pure Swift and must pass Linux CI.
3. **Rollback of parsing behavior:** parsers are additive; raw file retention (Tier 3) and un-synced-on-failure semantics allow re-parse without re-download.

## Security, privacy, accessibility

1. FIT files carry sensitive health data (heart rate, SpO2, **GPS coordinates in `ActivityRecord`**). Data stays on-device in SwiftData and the app files directory; no network transmission is added by this plan. Location precision in `ActivityRecord` follows the user's HealthKit/export preferences — no export of new types exists (decision 3).
2. No secrets, credentials, or configuration values are involved; no new dependencies beyond the already-pinned FITSwiftSDK (a fork is only a fallback decision, see Risks).
3. Accessibility: not applicable — this plan adds no UI. (Dashboard surfacing of new data is out of scope.)

## Documentation

1. Update `docs/ARCHITECTURE.md`: the module table row `FitCodec (planned)` becomes the actual parser set; add a short concept paragraph on the three parser tiers (typed / generic capture / raw retention). Concept-level only — no file inventories, symbol names, or config values copied into `docs/`.

## Tests and validation

1. Fixtures: Gadgetbridge `app/src/test/resources/*.fit` (notably `TestFitMessageTypeParsing.fit`, already copied to `Tests/GarminCoreTests/Fixtures/`, plus the course/settings/developer-field files) **and** the user's own watch captures (activity, monitoring, sleep — requested in Q5).
2. New test files in `Tests/GarminCoreTests/`: `FitActivityParserTests`, `FitGenericCaptureParserTests`, `FitProfileDictionaryTests`, `FitHrvParserTests`, `FitVitalsParserTests`, extensions to `FitMonitoringParserTests`. Golden-vector style: assert parsed domain structs from fixtures; parser tests must run on Linux CI (`swift test`).
3. `Tests/PersistenceTests/`: model relationship/uniqueness tests for new models (iOS-only, guarded).
4. Phase 0 spike result (compressed timestamps present or not) is recorded in this file before P1 starts.

## Acceptance criteria

- `App/GarminSyncIos/Data/GarminFileSyncService.swift` routes every downloaded FIT file through `FitParserRegistry`; a FIT file whose type has no typed parser is captured by `FitGenericCaptureParser` or retained raw before `markItemSynced` — failure: an item is marked synced while its bytes were discarded unparsed.
- `Sources/GarminCore/FitActivityParser.swift` parses a fixture activity file into one `Workout` plus one `ActivityRecord` per `RecordMesg` — failure: record count in `ActivityRecord` rows differs from `RecordMesg` count in the fixture, or no `Workout` row exists.
- `Sources/GarminCore/FitActivityParser.swift` produces one `Workout` per `SessionMesg` in a multi-session (brick/triathlon) fixture — failure: sessions collapse into a single workout.
- `Sources/GarminCore/FitMonitoringParser.swift` persists `StressLevelMesg` field 3 (`body_energy`) as `BodyBatterySample` — failure: the field exists in a fixture but no `BodyBatterySample` row is created.
- `App/GarminSyncIos/Data/SyncPersistenceService.swift` persists `FitRestingHeartRateSample` and `FitRestingMetabolicRateSample` output (currently parsed and dropped) — failure: parser output exists but no `RestingHeartRateEntry`/`RestingMetabolicRateEntry` row is saved.
- `Sources/GarminCore/FitSleepParser.swift` persists `SleepAssessmentMesg` sub-scores as `SleepAssessmentEntry` — failure: a fixture containing SleepAssessment produces no assessment row.
- `Sources/GarminCore/FitGenericCaptureParser.swift` captures a message with global number 378 (TRAINING_LOAD, no typed class) with its raw field values — failure: the message is absent from the capture or decoding throws.
- `Sources/GarminCore/FitProfileDictionary.swift` resolves global message 378 field 3 to name `training_load_acute` — failure: lookup returns nil or the wrong name.
- Phase 0 spike: decoding the user's real activity capture with the unmodified SDK either succeeds or the compressed-timestamp finding is recorded here with a chosen resolution — failure: a real capture throws `unexpectedCompressedTimestampHeaderFound` with no recorded decision.
- `Sources/Persistence/` schema migration: launching the app on iOS 17 with an existing store migrates to the new schema without data loss of `Device`/`ActivitySample`/`Workout`/`SleepSession`/`PaiScore` rows — failure: `ModelContainer` init throws or existing rows are gone after launch.
- Non-FIT downloads (`.deviceXml`, `.prg`, `.ulfLogs`, `.kpi`, `.errorShutdownReports`, `.iqErrorReports`, `.golfScorecard`) are written to the app files directory before `markItemSynced` — failure: bytes are discarded.
- A FIT parse failure leaves the item un-synced for retry on the next sync — failure: `markSynced` is sent after a failed parse.
- New `Persistence` models keep the `#if canImport(SwiftData)` and `@available(iOS 17, macOS 14, *)` guards — failure: the `Persistence` target fails to compile on Linux or below iOS 17.
- New `GarminCore` parser tests pass under `swift test` on Linux — failure: a parser test target fails to compile or run on Linux.
- `.glucose` files produce a raw `CapturedFitMessage` row and no semantic model — failure: decoding a glucose fixture crashes or produces a semantic row from undefined fields.
- Raw ECG samples (`ECG_RAW_SAMPLE`) are not written to SwiftData; only `EcgSummaryEntry` is persisted — failure: raw sample volume appears in the SwiftData store.

## Owning paths

| Path | Contents |
|---|---|
| `Sources/GarminCore/` | `FitParserRegistry.swift`, `FitActivityParser.swift`, `FitGenericCaptureParser.swift`, `FitProfileDictionary.swift`, `FitHrvParser.swift`, `FitVitalsParser.swift`, extended `FitMonitoringParser.swift` / `FitSleepParser.swift`, domain structs |
| `Sources/Persistence/` | new `@Model` classes listed above, versioned schema + migration plan |
| `App/GarminSyncIos/Data/GarminFileSyncService.swift`, `App/GarminSyncIos/Data/SyncPersistenceService.swift` | registry wiring and persistence of parser output |
| `Tests/GarminCoreTests/`, `Tests/PersistenceTests/`, `Tests/GarminCoreTests/Fixtures/` | parser tests and fixtures |
| `docs/ARCHITECTURE.md` | concept-level documentation update |
| `Package.swift` / `Package.resolved` | unchanged unless the Phase 0 spike forces an SDK fork decision |

## Open risks, assumptions, decisions needed

1. **Compressed-timestamp headers (highest risk).** The SDK throws on record headers with bit 7 set and aborts the whole file parse; Gadgetbridge implements them, so real watch files may contain them. None of the available fixtures use them. **Assumption to verify in P0 with the user's captures.** If present, a decision is required: (a) fork `fit-swift-sdk` via SPM and implement `decodeCompressedTimestampDataMessage()` (keeps "FITSwiftSDK for all parsing" true; dependency change), or (b) accept that affected files are retained raw. This assumption materially changes P1 scope and cost — escalated to the user.
2. **Which `GarminFileType` values the user's watch (vívoactive 5) actually offers** is unverified; the mapping table assumes Gadgetbridge's file-type semantics. P0 validates against real captures.
3. **Glucose semantics** are undefined in both the SDK and Gadgetbridge's profile — raw capture only until a dictionary entry exists.
4. **ECG raw sample volume** (potentially millions of points per file) is deliberately excluded from SwiftData; summary only. If the user wants raw ECG persisted, storage strategy needs a separate decision.
5. **P6 semantic model set** is derived from Gadgetbridge's dictionary; final model list is fixed when the full dictionary port lands (mechanical, low risk).
