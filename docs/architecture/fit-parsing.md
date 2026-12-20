# FIT Parsing

Downloaded FIT files are decoded with the official `FITSwiftSDK` `Decoder`
and reduced by parser classes (`GarminCore`) into plain sample structs for
persistence and HealthKit export.

## Monitoring parsing

Monitoring FIT files (types 128/28, 128/32, …) are decoded by
`FitMonitoringParser`:

- `FitMonitoringSample` — per-`MonitoringMesg` heart rate, calories, steps,
  distance, cycles, active time, ascent/descent and moderate/vigorous
  intensity minutes.
- `FitRestingHeartRateSample` — from `MonitoringHrDataMesg` (all-day and
  current-day resting heart rate); messages without any value are ignored.
- `FitRestingMetabolicRateSample` — from `MonitoringInfoMesg`.
- The FIT spec leaves `timestamp_16` in monitoring messages to be resolved by
  the reader: the port of Android's `FitMonitoring.computeTimestamp` computes
  the sample date from the last full timestamp with signed 16-bit rollover
  handling; messages without any timestamp inherit the previous one.

## Sleep parsing

Sleep FIT files (type 128/49) are decoded by `FitSleepParser`:

- Listens to `SleepLevelMesg` for sleep stage data (awake, light, deep, REM).
- Listens to `EventMesg` for start/stop events marking the in-bed period.
- Builds a `FitSleepSession` with start/end dates and per-stage events.

## Design note

Unlike Gadgetbridge's custom 6,650-line FIT codec, message decoding itself is
fully delegated to the SDK; the parsers only map the FIT profile messages to
sample types. The Gadgetbridge `TestFitMessageTypeParsing.fit` fixture (which
exercises monitoring, monitoring-info and monitoring-hr-data) is shipped
under `Tests/GarminCoreTests/Fixtures` and decoded in the test suite;
timestamp rollover is covered with SDK-encoded monitoring files.
