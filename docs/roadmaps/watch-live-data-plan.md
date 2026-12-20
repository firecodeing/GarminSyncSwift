# Plan

**Feature: Stream live metrics from the watch over BLE and display them in the iOS app**

Status: planning complete. Date: 2026-12-20.

Covers roadmap item Phase 6 → "Realtime & external integrations" → "Realtime metrics" (R1: streaming
layer, R2: app UI). User decisions were settled in an interview transcript kept at
`~/.vibe/state/watch-live-data-plan-interview.md` (not version-controlled).

## Confirmed decisions (user-owned, settled in interview)

1. **User-started live session.** The app streams live metrics only while the user has explicitly
   started a session: a Start/Stop button on the dashboard registers the realtime services and shows
   a live screen. The session stops on Stop, on watch disconnect, and when the app is backgrounded.
   No continuous background streaming, no workout detection.
2. **First-version metrics: heart rate, steps, calories, floors, body battery.** SpO2, respiration
   rate, RR intervals (HRV), and raw accelerometer are deferred; the same per-service callback
   plumbing generalizes to them later.
3. **Phone app only.** No Connect IQ watch app; a watch app would require MLR (reliable multilink)
   and watch-app install, which ROADMAP.md scopes out of the MVP as a separate follow-up.

## Repository facts (verified against current code)

1. `Sources/GarminCore/CommunicatorService.swift` already defines the multilink realtime service IDs:
  `realtimeHeartRate = 6`, `realtimeSteps = 7`, `realtimeCalories = 8`, `realtimeFloors = 9`,
  `realtimeBodyBattery = 20` (plus deferred ones: intensity 10, HRV 12, stress 13, accelerometer 16,
  SpO2 19, respiration 21, active time 26, keepAlive 22).
2. `CommunicatorV2` (Sources/GarminCore/CommunicatorV2.swift) already routes incoming ML packets:
  handle 0 goes to handle management; any other handle with a registered `CommunicatorServiceCallback`
  gets its payload (handle byte stripped) delivered to `onMessage`. `registerService(_:reliable:)`
  writes the register request but stores **no** callback, and `resolveCallback(for:)` only resolves
  GFDI or callbacks parked in `pendingCallbacks` by `startTransfer`. Consequence: registering a
  realtime service today gets its register response answered by immediately closing the service.
  The plan therefore extends `CommunicatorV2` with callback-aware registration (see below).
3. Payload layouts were ported from the Gadgetbridge reference checkout
  (`service/devices/garmin/communicator/v2/CommunicatorV2.java` and `Realtime*Callback.kt`):

| Service | Payload layout (little-endian) | Gadgetbridge behavior |
|---|---|---|
| Heart rate (6) | byte 0: type, byte 1: hr (u8), byte 2: resting hr (u8) | broadcast only when hr > 0 |
| Steps (7) | u32 steps @0, u32 daily goal @4 | absolute values |
| Calories (8) | u32 total @0, u32 active @4 | absolute values |
| Floors (9) | u16 ascended @0, u16 descended @2, u16 ascend target @4 | absolute values |
| Body battery (20) | u8 raw; 0x7F means unknown | raw value is the percentage |

4. Gadgetbridge implements callbacks for nine services; intensity, stress, and active time have no
  reference callback and are out of this plan.
5. App wiring: `BLEGarminRepository` (App/GarminSyncIos/Data/Repositories/) owns the `CommunicatorV2`
  instance; dashboard state flows `DashboardStateUseCase` → Combine publishers →
  `DashboardViewModel` → SwiftUI `DashboardView`; `GarminFileSyncService` shows the pattern of
  marshaling GFDI packets to the MainActor with `Task { @MainActor in }`.

## Design

### R1 — Streaming layer (Sources/GarminCore)

One public type per file, Foundation-only (no CoreBluetooth/Combine imports) so `GarminCore` keeps
compiling and testing on Linux CI.

| New type | File | Role |
|---|---|---|
| `RealtimeHeartRateCallback` | `RealtimeHeartRateCallback.swift` | `CommunicatorServiceCallback` for service 6; emits a sample only when hr > 0 |
| `RealtimeStepsCallback` | `RealtimeStepsCallback.swift` | service 7; emits steps + goal |
| `RealtimeCaloriesCallback` | `RealtimeCaloriesCallback.swift` | service 8; emits total + active calories |
| `RealtimeFloorsCallback` | `RealtimeFloorsCallback.swift` | service 9; emits ascended/descended/target floors |
| `RealtimeBodyBatteryCallback` | `RealtimeBodyBatteryCallback.swift` | service 20; 0x7F maps to unknown (nil) |
| `RealtimeMetricsSample` structs | one file per sample type | parser output DTOs (SwiftData-free) |
| `RealtimeMetricsSnapshot` | `RealtimeMetricsSnapshot.swift` | merged snapshot of the latest value per metric (all optional) |
| `RealtimeMetricsSession` | `RealtimeMetricsSession.swift` | session coordinator, see below |

Each callback bounds-checks its payload (minimum length per the table above) and drops short or
malformed payloads without crashing — the watch or a lost BLE notification can truncate a packet.

`RealtimeMetricsSession` owns the lifecycle:

1. `start()` registers exactly the five metric services on the given `CommunicatorV2`, each with its
   callback; each registration's `onConnect` writer is kept so the session can close the service.
2. Incoming payloads are parsed by the per-service callbacks and merged into a
   `RealtimeMetricsSnapshot`, published through an `onSnapshot` closure (GarminCore stays
   Combine-free).
3. `stop()` closes all five services via `CommunicatorV2.closeService` and clears registrations.
4. If the watch closes any of the five services (close response) or the GFDI service is closed
   (close-all on reconnect), the session reports `ended` and publishes no further snapshots; the app
   then requires a new user-started session.

`CommunicatorV2` extension (Sources/GarminCore/CommunicatorV2.swift): add callback-aware service
registration, e.g. `registerService(_:reliable:callback:)`, which parks the callback in
`pendingCallbacks` exactly like `startTransfer` does, so the register response routes subsequent
payloads to it instead of closing the service. `closeService(_:)` already exists and triggers
`onClose` on the registered callback.

### R2 — App layer (App/GarminSyncIos)

| New/changed type | File | Role |
|---|---|---|
| `LiveMetricsRepository` protocol | `Domain/Repositories/LiveMetricsRepository.swift` | `snapshot: AnyPublisher<LiveMetricsSnapshot?, Never>`, `isActive: AnyPublisher<Bool, Never>`, `start()`, `stop()` |
| `LiveMetricsSnapshot` entity | `Domain/Entities/LiveMetricsSnapshot.swift` | domain mapping of the core snapshot (optional fields per metric) |
| `LiveMetricsService` | `Data/LiveMetricsService.swift` | `@MainActor` implementation; drives `RealtimeMetricsSession` through `BLEGarminRepository.communicator`, marshals core closures to the MainActor, auto-stops on disconnect and on app backgrounding |
| `LiveSessionUseCase` | `Domain/UseCases/LiveSessionUseCase.swift` | start/stop use case used by the UI |
| `LiveViewModel` | `Presentation/Features/Live/LiveViewModel.swift` | observes the repository, exposes the five metric rows and session state |
| `LiveView` | `Presentation/Features/Live/LiveView.swift` | live screen: five metric rows, each showing the latest value or a "waiting for data" placeholder; Start/Stop control |
| `DashboardView` / `DashboardViewModel` | existing files | gain a Live Metrics section with the Start/Stop button (disabled while disconnected) and a link to the live screen while a session is active |

Lifecycle rules implemented by `LiveMetricsService`:

1. Start: requires an active BLE connection; creates the session and registers the five services.
2. Snapshot updates arrive on the MainActor and are republished to the repository publishers.
3. Stop triggers: user Stop tap, `connectionState` leaving `.connected`, and app backgrounding
   (`UIApplication.didEnterBackgroundNotification`). Each closes the services and clears the
   published snapshot so the live screen shows placeholders again.
4. If the watch ends the session (service close or GFDI close-all), the service publishes
   `isActive = false` and the user restarts from the dashboard.

### Data, persistence, privacy

Live samples are display-only: they are **not** written to SwiftData and **not** exported to
HealthKit in this feature. Rationale: synced monitoring FIT files already persist heart rate,
steps, and calories through file sync; persisting every live sample would duplicate that data and
add a schema migration for ephemeral values. This is an assumption (see below), not a confirmed
decision.

No new permissions: the app already holds `bluetooth-central` background capability. No data leaves
the device; live metrics stay in memory only.

### Errors and edge cases

1. Truncated or short payloads are dropped per callback (bounds-checked parsing); no crash, no
  snapshot update for that packet.
2. Heart rate 0 means "no reading" and produces no sample; body battery 0x7F means unknown and
  displays as a placeholder.
3. Watch-initiated service close or GFDI close-all (reconnect) ends the session; the UI returns to
  the idle state and the user restarts.
4. Streaming rate is determined by the watch; the UI shows only the latest value per metric, with no
  smoothing or interpolation.

### Tests

1. `Tests/GarminCoreTests/RealtimeMetricsCallbackTests.swift`: golden payload vectors per service
  (valid, truncated, hr == 0, body battery 0x7F) — must run under `swift test` on Linux.
2. `Tests/GarminCoreTests/RealtimeMetricsSessionTests.swift`: scripted `CommunicatorTransport` stub
  (pattern of `CommunicatorV2Tests`) verifying registration of the five services, payload routing to
  the right parser, stop closing all five, and session-ended on watch close.
3. `Tests/GarminCoreTests/CommunicatorV2Tests.swift` (extension): callback-aware registration routes
  payloads to the stored callback instead of closing the service.
4. App tests (`App/GarminSyncIosTests/`): `LiveMetricsServiceTests` with a stub repository/communicator
  (pattern of `StubCommunicatorTransport`) covering start, snapshot publishing on MainActor, and
  auto-stop on disconnect/background; `LiveViewModelTests` for the five rows and placeholders.

### Documentation

`docs/architecture/protocol-layers.md` gains one concept-level section "Realtime metric services"
explaining that the Garmin ML service supports on-demand realtime metric streams registered per
client, distinct from file sync, and why the app registers them only for a user-started session.
No implementation inventories, symbol lists, or config values go into `docs/`.

### Validation and rollout

1. Manual on-watch smoke test against the user's watch: start a session, confirm all five metric
  streams arrive and the live screen updates; stop, disconnect, and background the app and confirm
  the session ends each time.
2. No data migration (display-only, no schema change); no configuration or secrets.
3. Rollback: the feature is opt-in (Start button); reverting the commit removes it cleanly.
4. Compatibility: new `GarminCore` types stay Foundation-only so Linux CI (`swift build`/`swift test`)
  keeps passing; app changes target iOS 17 SwiftUI as the rest of the app.

## Assumptions (not user-confirmed)

1. Live samples are display-only (no SwiftData persistence, no HealthKit export) — see the data
   section; if persistence is wanted later it is a separate scope decision.
2. The watch keeps a registered realtime service streaming for the lifetime of the connection; no
   keep-alive service (22) port is planned — to be verified during the on-watch smoke test.
3. The five first-version metrics cover the user's need; deferred metrics (SpO2, respiration, RR
   intervals, accelerometer) reuse the same callback plumbing.

## Acceptance Criteria

- `RealtimeHeartRateCallback` (Sources/GarminCore/RealtimeHeartRateCallback.swift) turns a 3-byte
  payload `[type, hr, resting]` into a sample, and a payload shorter than 3 bytes or with hr == 0
  produces no sample and no crash.
- `RealtimeStepsCallback`, `RealtimeCaloriesCallback`, and `RealtimeFloorsCallback`
  (Sources/GarminCore/) parse u32 steps+goal, u32 total+active calories, and 3×u16 floors
  respectively, and drop truncated payloads without crashing.
- `RealtimeBodyBatteryCallback` (Sources/GarminCore/RealtimeBodyBatteryCallback.swift) maps raw byte
  0x7F to an unknown (nil) level and any other byte to that percentage value.
- `CommunicatorV2` (Sources/GarminCore/CommunicatorV2.swift) routes payloads arriving on a registered
  realtime service to the stored callback: with today's code a register response for a non-GFDI
  service without a parked callback closes the service immediately, and after this change the
  payloads reach `onMessage` of the registered callback.
- `RealtimeMetricsSession` (Sources/GarminCore/RealtimeMetricsSession.swift) registers exactly the
  five metric services on start and closes all five on stop; when the watch closes any of those
  services, the session reports ended and publishes no further snapshots.
- `LiveMetricsService` (App/GarminSyncIos/Data/LiveMetricsService.swift) republishes snapshot updates
  on the MainActor, and on watch disconnect or app backgrounding it stops the session and clears the
  published snapshot so no stale values survive.
- `LiveView` (App/GarminSyncIos/Presentation/Features/Live/LiveView.swift) shows the five metrics
  with a waiting placeholder for any metric that has not received a value, and the dashboard
  Start/Stop button (DashboardView) is disabled while the connection state is not `.connected`.
- After a Stop tap, disconnect, or backgrounding, no further snapshot updates reach `LiveViewModel`
  (App/GarminSyncIos/Presentation/Features/Live/LiveViewModel.swift).
- The new parsing and session tests in Tests/GarminCoreTests
  (`RealtimeMetricsCallbackTests.swift`, `RealtimeMetricsSessionTests.swift`) pass under `swift test`
  on Linux, and the app tests in App/GarminSyncIosTests pass under `make test`.

## Owning paths

| Path | Contents |
|---|---|
| `Sources/GarminCore/` | `RealtimeHeartRateCallback.swift`, `RealtimeStepsCallback.swift`, `RealtimeCaloriesCallback.swift`, `RealtimeFloorsCallback.swift`, `RealtimeBodyBatteryCallback.swift`, sample structs, `RealtimeMetricsSnapshot.swift`, `RealtimeMetricsSession.swift`, `CommunicatorV2.swift` (callback-aware registration) |
| `Tests/GarminCoreTests/` | `RealtimeMetricsCallbackTests.swift`, `RealtimeMetricsSessionTests.swift`, `CommunicatorV2Tests.swift` (extension) |
| `App/GarminSyncIos/Domain/` | `Repositories/LiveMetricsRepository.swift`, `Entities/LiveMetricsSnapshot.swift`, `UseCases/LiveSessionUseCase.swift` |
| `App/GarminSyncIos/Data/` | `LiveMetricsService.swift` |
| `App/GarminSyncIos/Presentation/` | `Features/Live/LiveView.swift`, `Features/Live/LiveViewModel.swift`, `Features/Dashboard/DashboardView.swift` + `DashboardViewModel.swift` (Start/Stop section) |
| `App/GarminSyncIosTests/` | `LiveMetricsServiceTests`, `LiveViewModelTests`, stubs |
| `docs/architecture/protocol-layers.md` | concept-level "Realtime metric services" section |
