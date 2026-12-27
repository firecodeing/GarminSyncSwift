# FIT Parsing

Downloaded FIT files are decoded with the official `FITSwiftSDK` `Decoder`
and reduced by typed parser classes (`GarminCore`) into plain sample structs
for persistence. `FitParserRegistry` picks the parser
for each downloaded file from its Garmin file type, so the sync flow never
deals with file-type specifics itself.

The parsed sample structs live in a dedicated `GarminEntities` library
target that declares no dependencies of its own — not even the FIT SDK —
so the models are plain data that any part of the package or app can use.
The parser classes stay in `GarminCore` and map the SDK-decoded values
into these models.

## Importing FIT files from device storage

FIT files can also reach the app from the iOS device's own storage, not only
from the paired watch. The Settings screen has an **Import FIT file** row
that opens a dedicated import screen where the user picks a `.fit` file.

- The file type is read from the FIT `file_id` message inside the file. When
  the type cannot be determined, the user picks it manually from the
  importable types — the app never guesses by trying every parser.
- Imported data is linked to a device so it appears alongside watch-synced
  data; when no device is registered or connected, the user chooses the
  source device (or explicitly imports without one).
- Imported data is persisted locally, matching the behavior of watch-synced
  data.

## File types and parsers

| FIT file type | Parser | Parsed content |
|---|---|---|
| Activity | `FitActivityParser` | Workout sessions, per-second records (heart rate, cadence, power, GPS, …), laps, events, time in heart-rate zones |
| Monitoring | `FitMonitoringParser` | Monitoring samples (heart rate, steps, calories, …), resting heart rate, resting metabolic rate, stress, body battery, SpO2, respiration rate, HRV samples, battery level |
| Sleep | `FitSleepParser` | Sleep session (stages, in-bed period), sleep assessments, naps, disruptions |
| HRV status | `FitHrvParser` | HRV summaries (weekly and last-night averages, baselines) and raw HRV samples |
| Weight / blood pressure | `FitVitalsParser` | Weight samples (weight, body fat, BMI, muscle mass) and blood pressure samples |

File types without a typed parser are marked synced and their bytes are
discarded. Each parser exposes its result as one data struct
(`FitActivityData`, `FitMonitoringData`, `FitSleepData`, `FitHrvData`,
`FitVitalsData`), wrapped by the registry in a `FitParseResult`.

## Monitoring parsing

Monitoring FIT files (types 128/28, 128/32, …) are decoded by
`FitMonitoringParser`:

- `FitMonitoringSample` — per-`MonitoringMesg` heart rate, calories, steps,
  distance, cycles, active time, ascent/descent and moderate/vigorous
  intensity minutes. The activity counters are **cumulative per day per
  activity bucket** (the record's activity type): each record re-states its
  bucket's running total since midnight, not a per-interval value. Records
  are kept raw with their activity bucket; values and daily totals are
  derived at read time — see
  [Health stats data](../ARCHITECTURE.md#health-stats-data).
- `FitRestingHeartRateSample` — from `MonitoringHrDataMesg` (all-day and
  current-day resting heart rate); messages without any value are ignored.
- `FitRestingMetabolicRateSample` — from `MonitoringInfoMesg`.
- Additional typed listeners cover stress, body battery, SpO2, respiration
  rate, HRV (value and beat intervals) and battery messages.
- Beyond the basic samples, monitoring parsing also covers Garmin's
  training and recovery metrics: Vo2 max, hill score, training readiness,
  recovery time, endurance score, functional threshold metrics (cycling and
  running), training status, and dive readiness.
- The FIT spec leaves `timestamp_16` in monitoring messages to be resolved by
  the reader: the port of Android's `FitMonitoring.computeTimestamp` computes
  the sample date from the last full timestamp with signed 16-bit rollover
  handling; messages without any timestamp inherit the previous one.

## Sleep parsing

Sleep FIT files (type 128/49) are decoded by `FitSleepParser`:

- Listens to `SleepLevelMesg` for sleep stage data (awake, light, deep, REM).
- Listens to `EventMesg` for start/stop events marking the in-bed period.
- Also listens to sleep-assessment, nap-event and sleep-disruption messages.
- Also parses sleep restless-moments counts.
- Builds a `FitSleepSession` with start/end dates and per-stage events, plus
  assessment, nap and disruption lists.
- When a watch reports no real sleep stages, the parser falls back to
  estimating the night from the raw sleep data the watch records (a port of
  Gadgetbridge's sleep-stage estimation); estimated nights are kept separate
  from watch-reported stages.

## Activity, HRV and vitals parsing

- `FitActivityParser` reduces an activity file to sessions, per-second
  records, laps, sports, events and time-in-zone samples.
- `FitHrvParser` reduces an HRV-status file to daily summaries and raw HRV
  samples.
- `FitVitalsParser` reduces weight-scale and blood-pressure files to weight
  and blood-pressure samples.

## Persistence and schema

Parsed samples are stored as SwiftData models in `Persistence`, every one
linked to the paired `Device`:

- Activity files → `Workout` (extended with distance, duration, average/max
  heart rate and calories), plus `WorkoutLap` and `ActivityRecord` linked to
  their `Workout`.
- Monitoring files → `ActivitySample` (extended with cycles, ascent/descent
  and intensity minutes) plus stress, body-battery, SpO2, respiration-rate,
  HRV, resting-heart-rate and resting-metabolic-rate entries.
- Sleep files → `SleepSession` (extended with an overall score) plus sleep
  assessment, nap and disruption entries.
- HRV-status files → HRV summary entries; weight and blood-pressure files →
  weight and blood-pressure entries.

The store schema is versioned (`PersistenceSchemaV1` → `PersistenceSchemaV2`)
with a `SchemaMigrationPlan`. Every change between versions is additive — new
models and optional attributes only — so a lightweight migration preserves
all existing rows.

## Sync routing

`GarminFileSyncService` routes every downloaded FIT file through
`FitParserRegistry`:

- No typed parser for the file type → the item is marked synced and the bytes
  are discarded.
- Parse failure → the item is left unsynced and retried on the next sync.
- Success → the parsed result is persisted locally.

## Design note

Unlike Gadgetbridge's custom 6,650-line FIT codec, message decoding itself is
fully delegated to the SDK; the parsers only map the FIT profile messages to
sample types. The Gadgetbridge `TestFitMessageTypeParsing.fit` fixture (which
exercises monitoring, monitoring-info and monitoring-hr-data) is shipped
under `Tests/GarminCoreTests/Fixtures` and decoded in the test suite;
timestamp rollover is covered with SDK-encoded monitoring files.
