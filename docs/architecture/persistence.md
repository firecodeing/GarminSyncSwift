# Persistence

`Persistence` holds the SwiftData `@Model` classes for the local store (the
counterpart of Gadgetbridge's GreenDAO schema). Like BLEKit, every source is
guarded with `#if canImport(SwiftData)` so the module compiles (empty) on
Linux, and each model is `@available(iOS 17, macOS 14, *)` because the
package still supports macOS 12/iOS 15; one public type per file:

- `Device` — a paired watch (`deviceId` unique, name, product name, firmware
  version, last sync date, battery level).
- `ActivitySample` — a monitoring sample (timestamp, heart rate, calories,
  steps, distance, active time) linked to its `Device`.
- `Workout` — title, sport, start/end dates, linked to its `Device`.
- `SleepSession` — start/end dates and deep/light/REM/awake durations.
- `PaiScore` — daily PAI value (`date` unique), linked to its `Device`.

The models are plain storage types for now: mapping from the `FitMonitoring*`
sample structs and the HealthKit export are the follow-up items. Tests use an
in-memory `ModelContainer` for round trips and assert the unique attributes
through `container.schema` (the in-memory store does not enforce unique
constraints on save).
