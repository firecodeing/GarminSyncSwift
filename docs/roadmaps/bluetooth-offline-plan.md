# Bluetooth Offline Support — Implementation Plan

Task: `fix-bluetooth-fallback` (rebased onto main @
`5a9b211f876fdd070c066e7b4fb71d0f4ffa8b9c`; originally planned against
`60d7dce`). Requirements R1, R2, R3,
plus the app-entry decision (ever-connected gate). Plan-only document; no
production code is changed by this file.

## Root-cause analysis

The app does not have an app-wide Bluetooth gate at the entry point
(`ContentView.swift:98-99` gates only on device *registration*, not
connectivity; `GarminSyncIosApp.swift` builds the BLE central without
blocking). The "whole app does not work" symptom comes from the dashboard and
insights features gating every display on the **live connection** instead of
on **persisted data**:

- **RC1 — Dashboard hides all synced data when disconnected.**
  `App/GarminSyncIos/Presentation/Screens/Dashboard/DashboardScreen.swift:24-27`
  renders `disconnectedContent` instead of `summaryContent` whenever
  `viewModel.connectedDevice == nil`, replacing every synced-data card with the
  single "Watch Not Connected" `disconnectedCard`
  (`DashboardScreen.swift:265`).
- **RC2 — Dashboard and detail view models wipe persisted data on disconnect.**
  `App/GarminSyncIos/Presentation/Screens/Dashboard/DashboardScreenViewModel.swift:65`
  (`loadHealthStats`) clears heart rate, activity and My Day stats when
  `connectedDevice == nil`, even though they exist in SwiftData. Since the
  PR #60 refactor (main @ `5a9b211`), graph loading no longer lives in the
  dashboard view model: it lives in the six detail screen view models —
  `ActivityDetailScreenViewModel.swift:49`, `BodyBatteryDetailScreenViewModel.swift:40`,
  `HeartRateDetailScreenViewModel.swift:40`, `HrvDetailScreenViewModel.swift:40`,
  `SleepDetailScreenViewModel.swift:69`, `StressDetailScreenViewModel.swift:52` —
  each of which clears its samples/series when `connectedDevice == nil`, so
  detail charts are empty too.
- **RC3 — Insights empty state keys off connectivity, not data (R3).**
  `App/GarminSyncIos/Presentation/Screens/Insights/InsightsScreenViewModel.swift:19-22`
  sets `snapshot = nil` when the device disconnects, and
  `InsightsScreenViewModel.swift:33-34` (`load()`) returns early with
  `snapshot = nil` when no device is connected. `InsightsScreen.swift:15-18`
  then renders `statusContent` → `noDataCard` ("No synced data yet",
  `InsightsScreen.swift:348-353`) even though persisted data exists for the
  device. The empty state reflects connectivity, not data availability.
- **RC4 — The dashboard cannot distinguish Bluetooth-off from
  watch-not-connected (R2).**
  `App/GarminSyncIos/Domain/UseCases/DashboardStateUseCase.swift:5-12` exposes
  no `bluetoothState` publisher, and
  `App/GarminSyncIos/Data/Repositories/BLEGarminRepository.swift:136-148`
  (`garminCentral(_:didUpdateState:)`) collapses every non-`.poweredOn` state
  into `connectedDevice = nil` / `connectionState = .disconnected`. No
  warning can be built on the dashboard today because the information is not
  wired to it.
- **RC5 — The offline device identity is erased exactly when needed.**
  `App/GarminSyncIos/Data/BackgroundSyncManager.swift:26-33` sinks
  `connectedDevice` and calls `store.updateLastConnectedDevice(device)` for
  **every** emission including `nil`; `DeviceRegistrationStore.swift:37-38`
  then writes `lastConnectedDeviceId = nil`. Because `connectedDeviceSubject`
  is a `CurrentValueSubject` whose initial value is `nil`, the stored id is
  erased at every app launch and on every disconnect — so no persisted
  identity is available for offline queries. `forgetDevice()`
  (`DeviceRegistrationStore.swift:47-50`) also does not clear it.
  Note: the app-entry gate (`ContentView.swift:98-99`) correctly keys on the
  registration flag, not on this id — the entry decision below keeps it that
  way, so the RC5 fix must not change the gate.

Persisted data is already keyed by device id
(`SyncPersistenceService+HealthStats.swift` filters by
`device?.deviceId == deviceId`), and `DeviceRegistrationStore` already
persists the last connected device id in `UserDefaults` — the fix is to
retain that identity and use it as the query key when no watch is connected.

## # Plan

### Owning paths

- `App/GarminSyncIos/Data/DeviceRegistrationStore.swift`
- `App/GarminSyncIos/Data/BackgroundSyncManager.swift`
- `App/GarminSyncIos/Domain/Repositories/DeviceRegistrationRepository.swift`
- `App/GarminSyncIos/Domain/UseCases/DashboardStateUseCase.swift`
- `App/GarminSyncIos/Presentation/Screens/Dashboard/DashboardScreenViewModel.swift`
- `App/GarminSyncIos/Presentation/Screens/Dashboard/DashboardScreen.swift`
- `App/GarminSyncIos/Presentation/Screens/Dashboard/ActivityDetailScreenViewModel.swift`
- `App/GarminSyncIos/Presentation/Screens/Dashboard/BodyBatteryDetailScreenViewModel.swift`
- `App/GarminSyncIos/Presentation/Screens/Dashboard/HeartRateDetailScreenViewModel.swift`
- `App/GarminSyncIos/Presentation/Screens/Dashboard/HrvDetailScreenViewModel.swift`
- `App/GarminSyncIos/Presentation/Screens/Dashboard/SleepDetailScreenViewModel.swift`
- `App/GarminSyncIos/Presentation/Screens/Dashboard/StressDetailScreenViewModel.swift`
- `App/GarminSyncIos/Presentation/Screens/Insights/InsightsScreenViewModel.swift`
- `App/GarminSyncIos/Presentation/Screens/Insights/InsightsScreen.swift`
- `App/GarminSyncIos/Presentation/Components/ConnectionWarningBanner.swift` (new)
- `App/GarminSyncIos/Presentation/ContentView.swift` (app-entry gate)
- `App/GarminSyncIos/Presentation/AppTab.swift` (reviewed; no change expected —
  the tab bar is simply not rendered while the entry gate is closed)
- `App/GarminSyncIos/GarminSyncIosApp.swift` (wiring only)
- Tests: `App/GarminSyncIosTests/Data/DeviceRegistrationStoreTests.swift`,
  `App/GarminSyncIosTests/Data/BackgroundSyncManagerTests.swift`,
  `App/GarminSyncIosTests/Presentation/DashboardScreenViewModelTests.swift`,
  `App/GarminSyncIosTests/Presentation/InsightsScreenViewModelTests.swift`,
  `App/GarminSyncIosTests/Presentation/SleepDetailScreenViewModelTests.swift`,
  `App/GarminSyncIosTests/Presentation/StressDetailScreenViewModelTests.swift`,
  plus new detail view model tests for `ActivityDetailScreenViewModel`,
  `BodyBatteryDetailScreenViewModel`, `HeartRateDetailScreenViewModel` and
  `HrvDetailScreenViewModel` (none exist yet; follow the existing
  `*DetailScreenViewModelTests` naming).

### Confirmed decisions (from the user request, R1–R3)

1. The app remains usable when Bluetooth is off or the watch is not
   connected: every screen that reads local persistence renders synced data.
2. The dashboard shows a warning when the device is not connected, and the
   warning distinguishes "Bluetooth is off" from "watch not connected".
3. The insights "No synced data yet" empty state reflects actual data
   availability, not connectivity.
4. **App-entry decision (user, verbatim):** "When never a device is connected
   show only the 'scan for devices' screen. no tab bar. When the device is
   connected, then show the full app." — clarified: "ever connected" means a
   device registered/connected **at least once**. Never-connected users (no
   device registered/connected at least once) see only the scan-for-devices
   screen with no tab bar; anyone with a registered device gets the full app,
   including offline access to synced data and the dashboard warning banner,
   even when currently disconnected or with Bluetooth off. "Ever connected" is
   defined precisely as `DeviceRegistrationStore.isDeviceRegistered == true`
   (UserDefaults `hasRegisteredDevice` flag, set by `markDeviceRegistered()` on
   the first successful connection, cleared by `forgetDevice()`). The entry
   gate must not depend on `connectedDevice`, `connectionState`,
   `bluetoothState`, or `lastConnectedDeviceId` (the RC5-affected value).

### Feature availability when Bluetooth is off / watch not connected

| Screen / feature | Behavior while disconnected |
|---|---|
| Dashboard summary cards + detail charts | Available — render persisted data for the last known device |
| Insights tab | Available — renders persisted insights for the last known device |
| Settings (Device, Sync, Connection, About, Appearance) | Available (unchanged) |
| Scan for devices (Settings → Device) | Available but requires Bluetooth on (existing "Bluetooth Off" unavailable view unchanged) |
| Sync toolbar button | Disabled unless `connectionState == .connected` (existing behavior kept) |
| Live Metrics | Reachable; shows no live values while disconnected (existing behavior unchanged) |

Never-connected users (no device ever registered/connected — entry decision)
do not see any of the above: `ContentView` renders only the Scan for Devices
screen with no tab bar.

### Assumptions (flagged for review; none change R1–R3 scope)

- **A1** — Warning variant mapping: `bluetoothState` `.poweredOff`,
  `.unauthorized` or `.unsupported` → Bluetooth-off message; any other state
  (`.poweredOn`, `.unknown`, `.resetting`) while not connected →
  watch-not-connected message. Applies to ever-connected (registered) users
  only; never-connected users never see the dashboard (entry decision).
- **A2** — Live Metrics behavior while disconnected is deliberately unchanged
  (out of R1–R3 scope).
- **A3** — The warning is implemented as a new shared component
  (`ConnectionWarningBanner.swift`); adding a file under
  `App/GarminSyncIos/` requires regenerating the Xcode project
  (`cd App && xcodegen`, i.e. `make configure`) per `AGENTS.md`.

Note: the offline data identity (the last connected device id retained in
`UserDefaults`, steps 1-2) is a design decision of this plan, not an
assumption — it exists so ever-connected-but-disconnected users can load
persisted data (AC-1, AC-2, AC-4).

### Steps

1. **Retain the last connected device identity (fixes RC5).**
   - `DeviceRegistrationRepository.swift`: add
     `var lastConnectedDeviceIdPublisher: AnyPublisher<UUID?, Never> { get }`.
   - `DeviceRegistrationStore.swift`: back it with a
     `CurrentValueSubject<UUID?, Never>` initialized from `UserDefaults`,
     updated in the `lastConnectedDeviceId` setter; `forgetDevice()` also
     removes the `lastConnectedDeviceId` key (`removeObject`) and sends `nil`.
   - `BackgroundSyncManager.swift:26-33`: only call
     `store.updateLastConnectedDevice(_:)` and `markDeviceRegistered()` when
     the emitted device is non-`nil`, so disconnects and app launches no
     longer erase the stored id.
2. **Expose Bluetooth state and a resolved data device id (fixes RC4).**
   - `DashboardStateUseCase.swift`: add `bluetoothState:
     AnyPublisher<BluetoothState, Never>` and `dataDeviceId:
     AnyPublisher<String?, Never>` to `DashboardStateSnapshot`; the initializer
     gains `registrationRepository: DeviceRegistrationRepository`;
     `dataDeviceId` combines `connectedDevice` with
     `registrationRepository.lastConnectedDeviceIdPublisher`:
     connected device id when connected, otherwise the retained last known id.
   - `GarminSyncIosApp.swift`: create `registrationStore` before
     `dashboardStateUseCase` (currently lines 99 vs 84) and pass it in.
3. **Dashboard and detail view models load persisted data without a
   connection (RC2).**
   - `DashboardScreenViewModel.swift`: add `@Published var bluetoothState:
     BluetoothState = .unknown` and `@Published var dataDeviceId: String?`,
     sunk from the state snapshot; `loadHealthStats()` (guard at line 65)
     guards on `dataDeviceId` instead of `connectedDevice`; reload stats when
     `dataDeviceId` changes.
   - The six detail screen view models — `ActivityDetailScreenViewModel.swift:49`,
     `BodyBatteryDetailScreenViewModel.swift:40`, `HeartRateDetailScreenViewModel.swift:40`,
     `HrvDetailScreenViewModel.swift:40`, `SleepDetailScreenViewModel.swift:69`,
     `StressDetailScreenViewModel.swift:52` — each sink `dataDeviceId` instead
     of `connectedDevice` and guard `load()` on `dataDeviceId`, so detail
     samples and graph series load from persistence while disconnected.
4. **Dashboard always shows synced data plus a connection warning (RC1, R1,
   R2).**
   - `DashboardScreen.swift`: remove the `connectedDevice == nil` branch
     (lines 24-27) so `summaryContent` always renders; render the warning
     banner at the top of the summary when `connectionState != .connected`,
     with the variant chosen by `bluetoothState` per assumption A1; keep the
     existing "Open Settings" action (`selectedTab = .settings`); delete the
     now-unused `disconnectedContent`/`disconnectedCard`.
   - New `Presentation/Components/ConnectionWarningBanner.swift`: a
     `CardSurface`-based banner parameterized by system image, title, message
     and action, matching the existing component conventions.
   - All new strings use `String(localized:)` per
     `docs/architecture/localization.md`.
   - The Sync toolbar button stays disabled unless
     `connectionState == .connected` (existing behavior, kept —
     `DashboardScreen.swift:38` binds `viewModel.syncDisabled`, whose
     predicate lives in `DashboardScreenViewModel.swift:93`).
5. **Insights loads persisted data without a connection (RC3, R3).**
   - `InsightsScreenViewModel.swift`: sink `dataDeviceId` instead of
     `connectedDevice`; clear the snapshot only when `dataDeviceId == nil`;
     `load()` guards on and queries with `dataDeviceId`.
   - `InsightsScreen.swift`: no structural change — `noDataCard` now appears
     only when the loaded snapshot `isEmpty` or no data device id exists.
6. **App-entry gate (entry decision).**
   - `ContentView.swift:98-99` already gates on `registrationViewModel.isDeviceRegistered`:
     unregistered → `ScanScreen` only (line 150), no `TabView`/tab bar; registered → full
     tab app. Keep this gate exactly on the registration flag; do not switch
     it to `connectedDevice`, `connectionState`, `bluetoothState`, or
     `lastConnectedDeviceId`.
   - Ensure the RC5 changes (step 1) do not affect the gate: `markDeviceRegistered()`
     (called from `BackgroundSyncManager` on first connect) sets the flag;
     `forgetDevice()` clears it and clears `lastConnectedDeviceId`, returning
     the user to the scan-only screen.
   - `AppTab.swift` requires no change — the tab bar is simply not rendered
     while the gate is closed. `GarminSyncIosApp.swift` wiring is unchanged
     beyond step 2.
7. **Tests (Swift Testing + sourcery-generated mocks, per
   `docs/architecture/testing.md`).**
   - `DeviceRegistrationStoreTests`: publisher emits the stored id at init;
     setter updates the publisher; `forgetDevice()` clears id and publisher.
   - `BackgroundSyncManagerTests`: a `nil` `connectedDevice` emission does not
     clear the stored `lastConnectedDeviceId`; a non-`nil` emission updates it
     and marks the device registered.
   - `DashboardScreenViewModelTests`: `bluetoothState`/`dataDeviceId` update from the
     state snapshot; with `connectedDevice == nil` and a `dataDeviceId` set,
     `loadHealthStats` queries the use cases with the fallback id and
     populates stats.
   - Detail screen view model tests (`SleepDetailScreenViewModelTests`,
     `StressDetailScreenViewModelTests`, plus new tests for
     `ActivityDetailScreenViewModel`, `BodyBatteryDetailScreenViewModel`,
     `HeartRateDetailScreenViewModel`, `HrvDetailScreenViewModel`): with
     `connectedDevice == nil` and a `dataDeviceId` set, `load()` queries the
     stats/graph-series use cases with the fallback id and populates samples
     and series while disconnected.
   - `InsightsScreenViewModelTests`: update `snapshotClearedWhenDeviceDisconnects`
     and `loadWithoutConnectedDeviceClearsSnapshot` — clearing now happens
     when `dataDeviceId == nil`; with a fallback `dataDeviceId` and no
     connection, `load()` queries `HealthInsights` with that id and populates
     the snapshot.
   - Test helpers constructing `DashboardStateSnapshot`
     (`DashboardScreenViewModelTests.makeViewModel` at line 307,
     `InsightsScreenViewModelTests.makeViewModel` at line 109, and the detail
     screen view model test helpers) gain the two new publishers.
   - Regenerate mocks with `make mocks` (protocols changed:
     `DeviceRegistrationRepository`, `DashboardStateUseCaseProtocol` snapshot).
8. **Validation and rollout.**
   - Regenerate the Xcode project (`cd App && xcodegen` / `make configure`)
     because of the new component file (A3).
   - Build and test only via the Xcode MCP tools (`mcp_xcode.BuildProject`,
     `mcp_xcode.RunAllTests`) per `AGENTS.md` — never `xcodebuild` directly.
   - `swiftformat --lint .` and `swiftlint` clean before commit.
   - Rollout: no migration, no config, no secrets; rollback is a plain revert
     (the `UserDefaults` semantics change is backward compatible — old installs
     simply re-learn the id on next connect).

### Acceptance criteria

- **AC-1 (R1)** — Owner: `DashboardScreen.swift`, `DashboardScreenViewModel.swift`.
  With a registered device that has persisted sync data and the watch
  disconnected (`connectedDevice == nil`), the dashboard renders the summary
  data cards populated from persistence instead of only the "Watch Not
  Connected" placeholder. **Fails if:** with `connectedDevice == nil` and
  persisted samples for the last device, `DashboardScreen` renders
  `disconnectedContent`/placeholder cards without the synced values.
- **AC-2 (R1)** — Owners: `ActivityDetailScreenViewModel.swift`,
  `BodyBatteryDetailScreenViewModel.swift`, `HeartRateDetailScreenViewModel.swift`,
  `HrvDetailScreenViewModel.swift`, `SleepDetailScreenViewModel.swift`,
  `StressDetailScreenViewModel.swift`. While disconnected with a known data
  device, each detail screen view model's `load()` returns persisted samples
  and graph series so detail charts work offline. **Fails if:** a detail view
  model's `load()` clears or returns empty (`series = nil`, samples `[]`)
  solely because `connectedDevice == nil` while `dataDeviceId` is set.
- **AC-3 (R2)** — Owner: `DashboardScreen.swift`,
  `ConnectionWarningBanner.swift`. When `connectionState != .connected` a
  warning banner is visible on the dashboard; `bluetoothState == .poweredOff`
  shows the Bluetooth-off variant and `bluetoothState == .poweredOn` shows the
  watch-not-connected variant. **Fails if:** no warning is visible while
  disconnected, or both states render the same (or the wrong) variant.
- **AC-4 (R3)** — Owner: `InsightsScreenViewModel.swift`, `InsightsScreen.swift`.
  With persisted data for the last device and the watch disconnected, the
  Insights tab renders the insights content; "No synced data yet" appears only
  when the loaded snapshot `isEmpty` or no data device id exists. **Fails if:**
  disconnected with persisted data yields `snapshot == nil` / the `noDataCard`.
- **AC-5 (R1 enabler)** — Owner: `BackgroundSyncManager.swift`,
  `DeviceRegistrationStore.swift`. The last connected device id survives a
  disconnect and an app relaunch. **Fails if:** after a disconnect (or relaunch)
  `lastConnectedDeviceId` is `nil` although a device was previously connected.
- **AC-6 (entry decision)** — Owner: `ContentView.swift`. When
  `isDeviceRegistered == false` (no device ever connected), `ContentView`
  renders only the ScanScreen with no TabView/tab bar; when
  `isDeviceRegistered == true`, it renders the full tab app regardless of
  `connectionState`/`bluetoothState` — including Bluetooth off or watch
  disconnected, where offline data (AC-1, AC-2, AC-4) and the dashboard
  warning (AC-3) must still appear. **Fails if:** the gate depends on
  `connectedDevice`, `connectionState`, `bluetoothState`, or
  `lastConnectedDeviceId`; a never-connected user sees the tab bar; or an
  ever-connected but disconnected user is locked out of the tabs or offline
  data.

Reconciliation with R1/R2: ever-connected (registered) users get the full app
with offline synced data (AC-1, AC-2, AC-4) and the dashboard warning (AC-3)
whenever Bluetooth is off or the watch is disconnected; only never-connected
users get the scan-only screen with no tab bar (AC-6).

### Non-goals

- No changes to BLEKit, the sync pipeline, `ScanScreen`, `LiveMetricsService`,
  or the SwiftData schema.
- No new dependencies, no configuration or secrets.
- No `docs/` page changes (localization strings are extracted automatically at
  build time).
