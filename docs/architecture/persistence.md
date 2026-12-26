# Persistence

`Persistence` is an app framework target (sources at `App/Persistence/`,
declared in `App/project.yml` alongside `Domain`, `Data`, and `Presentation`)
holding the SQLiteData `@Table` structs for the local store (the
counterpart of Gadgetbridge's GreenDAO schema). The store is a local-only
SQLite database — no CloudKit sync — created through `PersistenceDatabase`,
which provisions the database queue and defines the complete schema directly
with GRDB's Swift DDL API (STRICT tables, idempotent `.ifNotExists`
statements); there is no migration chain. One public type per file:

- `Device` — a paired watch (`deviceId` unique, name, product name, firmware
  version, last sync date, battery level).
- `ActivitySample` — a monitoring sample (timestamp, heart rate, calories,
  steps, distance, active time) linked to its `Device` by foreign key.
- `Workout` — title, sport, start/end dates, linked to its `Device`.
- `SleepSession` — start/end dates and deep/light/REM/awake durations.
- `PaiScore` — daily PAI value (`date` unique), linked to its `Device`.

Constraints are enforced in SQL (D3): `UNIQUE` on `devices.deviceId` and
`pai_scores.date`, and foreign keys with `ON DELETE SET NULL` on every
device and workout relationship, so deleting a device nulls the foreign keys
of its child rows without deleting them. The models are plain storage types:
mapping from the `FitMonitoring*` sample structs
the follow-up items. Tests use an in-memory database queue for round trips
and exercise the unique and foreign-key constraints directly against SQLite.

The store file lives in an App Group container shared between the app and
its home-screen widget extension, so both read the same database — the
widget recomputes readiness from it and refreshes after each sync. The
container replaced the app's private Application Support location; the move
involved no data migration, so existing on-device data is not carried over
and users re-sync. Because the widget reads the file from a separate
process while the app writes, the store is opened for concurrent access.
