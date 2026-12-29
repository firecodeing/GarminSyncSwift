# garmin_sync_ios

Garmin device sync for iOS — a Swift port of the Garmin implementation from
[Gadgetbridge](https://codeberg.org/Freeyourgadget/Gadgetbridge) (AGPL-3.0).

The goal is a native iOS app that talks to Garmin watches over BLE using the
GFDI protocol (communicator v2), syncs FIT files (activities, monitoring,
sleep, HRV, vitals).

## Status

The protocol core, BLE transport, communicator v2, file sync, FIT parsing
(activities, monitoring, sleep, HRV, vitals), and SQLite persistence
models are implemented and unit-tested. Synced sleep
stages are persisted too, so sleep history renders in the app. The SwiftUI app
shell with scan, a My Day–style summary dashboard, live metrics, insights, and
settings screens exists. The dashboard and the HRV detail screen both show the
same night's HRV average as reported by the watch; nights the watch did not
report show no value. The dashboard also shows a VO2 Max card with the latest
watch-reported estimate (ml/kg/min) and its sport category; when the watch has
not reported one, the card shows a placeholder. While a live metrics session
is active, the dashboard's goal gauges show the watch's realtime steps and
active-energy values, falling back to the last synced values per metric when
live data is unavailable. Still to come: background sync and a real-watch
smoke test.


- [x] COBS codec (Garmin framing variant) — `Sources/GarminCore/CobsCoDec.swift`
- [x] GFDI/FIT CRC-16 — `Sources/GarminCore/ChecksumCalculator.swift`
- [x] XXTEA (little-endian words, 128-bit key) — `Sources/GarminCore/Xxtea.swift`
- [x] GFDI message layer + GDI protobuf messages (SwiftProtobuf)
- [x] Communicator v2 session over BLE (Bluetooth transport in `GarminCore`;
      real-watch smoke test pending)
- [x] Auth negotiation, file sync (chunked V2 transfers with resume,
      following the Gadetbridge flow — see [Sync flow](#sync-flow)), FIT
      parsing (activities, monitoring, sleep, HRV, vitals)
- [x] SQLite persistence models (`Persistence`, via SQLiteData)
- [x] App UI: SwiftUI shell with scan, summary dashboard (including a VO2 Max
      estimate card), live metrics, insights, and settings screens
- [x] Live metrics: on-demand realtime streams from the watch during
      user-started sessions (heart rate, steps, calories, floors, body
      battery; display-only). Metrics the watch does not support are
      hidden from the live screen.
- [x] FIT file import from device storage (Settings → **Import FIT file**)
- [x] Home-screen widget: the small size shows the Training Readiness Score;
      the medium size shows the app's double activity goal gauge (active
      energy and steps against today's goals). Recomputed on device from the
      store shared with the app and refreshed when a sync completes
- [ ] Background sync (real-watch smoke test pending)

The on-device database lives in a container shared with the home-screen
widget extension so both can read the same store. There is no data
migration: existing on-device history is not carried over, so re-sync after
updating.

See [ROADMAP.md](ROADMAP.md) for the migration roadmap and
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the target architecture.

## Health stats

Monitoring records synced from the watch carry **cumulative per-day
counters** per activity bucket (steps, calories, distance, active time,
and similar): each record re-states its bucket's running total since
midnight, not a per-interval value. The app stores the raw records exactly
as the watch sends them and derives everything at read time — a derived
value of zero means no data (charts show gaps, never zero bars), and a
day's total is the day's latest cumulative value, never a sum of the day's
records. Heart rate remains a per-interval metric. Its history combines
monitoring samples with per-second workout records, so the heart-rate
chart and the latest reading include workout efforts alongside routine
monitoring readings.

## Sync flow

Watch-to-phone sync follows the Gadetbridge flow:

- The sync starts with a direct request for the watch's file list; the legacy
  GFDI sync handshake is not used (some watch firmwares freeze on it).
- Files download one at a time, and each file is marked synced on the watch
  right after it downloads and imports successfully.
- A file that fails is skipped without retry: it stays unsynced on the watch
  and is fetched again on the next sync.
- Pressing the sync button on the watch starts a sync.
- While a sync is running, Sync is disabled but the **Stop** button next to
  it is enabled and stops the sync gracefully: no new files are requested,
  the session ends as idle, and downloaded files are not marked synced —
  they are pulled again on the next sync.
- A sync shows as complete only after every file is downloaded and imported.
  File-list updates that arrive after completion are ignored: files
  discovered that late stay unsynced and are pulled on the next sync.
- Downloads that are not FIT files (for example KPI, golf scorecard, backup,
  and GPS data) are saved to an export folder on the device instead of being
  discarded.
- If a file cannot be saved locally, a transient alert appears; the file is
  not marked synced and is pulled again on the next sync.

The Sync settings page shows sync progress and the discovered file list.

### Debug logging

Debug builds include **Settings → Debug → Logging → Enable debug logging**.
The persisted toggle controls the sync logger's os.log and file output; logs
are stored in `Application Support/DebugLogs/sync.log`. Release builds keep
debug logging disabled.

**Settings → Debug → Debug Data → Clear Store** also resets this toggle and
deletes the log files.

The same **Debug Data** section offers **Insert Example Data** in debug
builds, once a device is registered: it seeds a realistic multi-week history
of activity, sleep, and health metrics so the summary and insights screens
have data to display. **Clear Store** wipes the seeded data again.

## Dependencies

- [apple/swift-protobuf](https://github.com/apple/swift-protobuf) — GDI
  protobuf message bindings generated from Gadgetbridge's `.proto` files
- [garmin/fit-swift-sdk](https://github.com/garmin/fit-swift-sdk) — official
  Garmin FIT SDK for Swift, used for FIT file parsing/encoding
- [pointfreeco/sqlite-data](https://github.com/pointfreeco/sqlite-data) —
  SQLite persistence for the app (SQLiteData with GRDB); declared in the
  Xcode project (`App/project.yml`), not the SPM package

## Building

The package declares iOS 18 only, but its debug log recorder synchronizes
with `NSLock`, so `swift build` and `swift test` also work on macOS from
the command line. To run the app and its tests, open `Package.swift` in
Xcode (File → Open…), select an iOS simulator destination, and run from
Xcode.

The package provides the libraries `GarminCore` (protocol, Bluetooth
transport, and FIT handling), `GarminProtobuf`, and `GarminEntities`
(dependency-free FIT parse models) — Bluetooth support is part of
`GarminCore`, not a separate library. The local SQLite store (`Persistence`)
is an app framework target, not a package library — see below.

Unit tests use mock implementations generated by
[Sourcery](https://github.com/krzysztofzablocki/Sourcery). The generated
files are not checked in: install Sourcery (e.g. `brew install sourcery`)
and run `make mocks` once after cloning — it regenerates the doubles for
the package and each app framework — before running the tests
(`make configure` also regenerates the Xcode project). CI installs
Sourcery and generates the mocks itself.

## iOS App (XcodeGen)

The iOS SwiftUI app lives in `App/` (iOS 18) and its Xcode project is
generated by [XcodeGen](https://github.com/yonaskolb/XcodeGen) from
`App/project.yml` — the `.xcodeproj` is not checked in. The project defines
four layer frameworks — `Domain`, `Persistence` (the local SQLite store),
`Data`, and `Presentation` — plus the app target and the home-screen
widget extension. Each framework keeps its sources under
`App/Modules/<Framework>/Source` and its tests beside them in
`App/Modules/<Framework>/Tests`, with a dedicated unit-test target per
framework; the app scheme runs all of them. To regenerate after
editing the spec, or on a fresh clone so the generated test doubles exist
first:

```sh
make configure   # generates the test doubles, then the Xcode project
```

To sign the app for device builds, copy `signing.env.example` to
`signing.env`, fill in your Apple Developer values (e.g. `DEVELOPMENT_TEAM`),
and run `make configure` again to regenerate the Xcode project with your
signing settings. Both `signing.env` and the generated `App/signing.yml` are
git-ignored — never commit real signing credentials. Simulator builds and
tests need no signing configuration.

## Code style

The codebase is formatted with
[SwiftFormat](https://github.com/nicklockwood/SwiftFormat) and linted with
[SwiftLint](https://github.com/realm/SwiftLint). Configuration lives in
`.swiftformat` and `.swiftlint.yml`, and CI enforces both. To check locally:

```sh
make check        # swiftlint + swiftformat --lint . (as CI runs them)
make lint-fix     # apply SwiftLint autocorrections
make format-fix   # apply SwiftFormat formatting
```

Or run the tools directly after `brew install swiftformat swiftlint`:
`swiftformat --lint .` and `swiftlint`.

## License

AGPL-3.0 — see [LICENSE](LICENSE). The protocol code is ported from
Gadgetbridge, copyright its contributors.
