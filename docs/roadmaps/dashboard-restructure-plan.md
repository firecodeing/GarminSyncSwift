# Plan: dashboard-restructure

## Owning paths
- App/GarminSyncIos/Presentation/ContentView.swift
- App/GarminSyncIos/Presentation/AppTab.swift
- App/GarminSyncIos/Presentation/DeviceRegistrationViewModel.swift (new)
- App/GarminSyncIos/Presentation/Features/Dashboard/DashboardView.swift
- App/GarminSyncIos/Presentation/Features/Settings/SettingsView.swift
- App/GarminSyncIos/Presentation/Features/Scan/ScanView.swift, ScanViewModel.swift
- App/GarminSyncIos/Domain/UseCases/DeviceRegistrationUseCase.swift (new), ScanStateUseCase.swift
- App/GarminSyncIos/Data/DeviceRegistrationStore.swift (new), BackgroundSyncManager.swift, Repositories/BLEGarminRepository.swift (no change expected)
- App/GarminSyncIos/GarminSyncIosApp.swift
- App/GarminSyncIosTests/ (new + updated tests)

## Key decision: what "device registered" means
`BackgroundSyncManager.lastConnectedDeviceId` (UserDefaults) is NOT a valid registration signal: its sink writes `device?.id` on every `connectedDevice` change, and `BLEGarminRepository.didDisconnect` sends `connectedDevice = nil`, so the key is cleared on every disconnect. There is no SwiftData Device model yet. Therefore introduce a dedicated sticky flag:

1. **App/GarminSyncIos/Data/DeviceRegistrationStore.swift (new)** — UserDefaults-backed store owning two keys: `lastConnectedDeviceId` (existing semantics: updated to `device?.id` on every connection change, cleared on disconnect) and `hasRegisteredDevice` (Bool, sticky: set true on first non-nil connection, never auto-cleared). Exposes `isDeviceRegistered` and an `AnyPublisher<Bool, Never>` (CurrentValueSubject-backed) so Presentation can observe changes.
2. **App/GarminSyncIos/Domain/UseCases/DeviceRegistrationUseCase.swift (new)** — `DeviceRegistrationUseCaseProtocol` exposing `isDeviceRegistered: AnyPublisher Bool`, implemented over the store (keeps Presentation independent of Data per docs/ARCHITECTURE.md layering).
3. **App/GarminSyncIos/Presentation/DeviceRegistrationViewModel.swift (new)** — @MainActor ObservableObject with `@Published var isDeviceRegistered: Bool`, sunk from the use case.
4. **BackgroundSyncManager.swift** — init takes the store; its `connectedDevice` sink calls `store.updateLastConnectedDevice(device)` (preserves current clear-on-disconnect behavior for background reconnect) and, when device != nil, `store.markDeviceRegistered()`. `lastConnectedDeviceId` becomes a computed property delegating to the store so existing BackgroundSyncManagerTests keep passing.
5. **GarminSyncIosApp.swift** — wires store → use case → view model; passes the registration view model into ContentView.

## Tab structure (ContentView.swift, AppTab.swift)
- AppTab gains `case settings`.
- TabView contains: Dashboard tab (always), Scan tab (only when `!registrationViewModel.isDeviceRegistered`), Settings tab (always). Extract a pure helper `AppTab.visibleTabs(isDeviceRegistered:)` returning `[AppTab]` so the visibility rule is unit-testable without SwiftUI rendering.
- Remove the toolbar `NavigationLink("Settings")` entirely.
- Initial selection: `.scan` when no device is registered (first-launch guidance), `.dashboard` otherwise. `.onChange(of: isDeviceRegistered)`: when registration flips true while `.scan` is selected, switch selection to `.dashboard` (the Scan tab disappears under the user after pairing).
- ContentView passes `dashboardViewModel`, `liveViewModel`, and `scanViewModel` into SettingsView.

## DashboardView.swift — health data only
- Keep: Heart Rate section, Trends section (DashboardChartsView), `.task { viewModel.loadHealthStats() }`, and the connection/sync error alert (sync can still be triggered from Settings, and both views observe the same DashboardViewModel).
- Remove: Device section, Status section, Live Metrics section, Sync Pipeline section, the Sync/Disconnect toolbar buttons, and the now-unused helpers (pipelineStepper, PipelineStepView, stepState/currentStepIndex, pipelineStatusText, batteryText/batterySymbol, lastSyncText, connectionStatus).
- Three empty states replace the single one:
  a. No device registered → "Set Up Your Watch" with a "Scan for Devices" button setting `selectedTab = .scan` (the Scan tab exists in this state).
  b. Registered but not connected → "Watch Not Connected" with an "Open Settings" button setting `selectedTab = .settings` (reconnect/sync live there now). This fixes the current copy "Connect a Garmin watch from the Scan tab", which would be wrong once the Scan tab is hidden.
  c. Connected but no synced data → keep the existing "No synced data yet" placeholder inside the Heart Rate section.
- DashboardViewModel is unchanged and is reused by SettingsView (it already aggregates connection state, device, battery, last sync, pipeline progress, discovered files, live-metrics state, and sync/disconnect/start/stop actions).

## SettingsView.swift — device hub + new tab root
- Signature becomes `SettingsView(dashboardViewModel:liveViewModel:scanViewModel:)`.
- Sections, moving the removed DashboardView code verbatim where possible:
  - Device: name, UUID, connection state.
  - Status: battery, last sync.
  - Sync: Sync button (disabled unless `.connected` and not `isSyncBusy`), Disconnect button (destructive), Sync Pipeline stepper + progress + status + discovered files list.
  - Live Metrics: Start/Stop Live Metrics buttons and "Open Live Metrics" NavigationLink to LiveView(liveViewModel).
  - Connection prefs: existing autoConnect/syncOnConnect toggles (unchanged).
  - Change Device: button that calls `dashboardViewModel.disconnect()` and navigates (NavigationLink) to ScanView(viewModel: scanViewModel) — this keeps scanning reachable when the Scan tab is hidden.
  - About: unchanged.
- Add the connection/sync error alert bound to `dashboardViewModel.errorMessage` (sync now starts here).

## ScanView.swift / ScanViewModel.swift — change-device flow support
- `BLEGarminRepository.startScanning()` guards on `connectedDevice == nil`, so scanning cannot start while a device is connected. Extend `ScanStateSnapshot`/`ScanStateUseCase`/`ScanViewModel` with a `connectedDevice` publisher, and in ScanView start (or restart) scanning when `connectedDevice` becomes nil, so the Settings "Change Device" flow (disconnect → push ScanView) actually scans once disconnect completes.

## Tests (App/GarminSyncIosTests/)
- New DeviceRegistrationStoreTests: `markDeviceRegistered` persists `hasRegisteredDevice`; flag survives `updateLastConnectedDevice(nil)` (sticky across disconnect); `lastConnectedDeviceId` still clears on nil.
- New DeviceRegistrationViewModelTests: published flag follows the use-case publisher.
- New AppTab visibility tests: `visibleTabs(isDeviceRegistered: false)` == [.dashboard, .scan, .settings]; `true` == [.dashboard, .settings].
- Update BackgroundSyncManagerTests constructor wiring for the injected store (behavior assertions unchanged).
- Extend ScanViewModelTests for the new connectedDevice publication.
- DashboardViewModelTests unchanged (view model reused as-is). No existing view-level tests exist for ContentView/SettingsView.

## Validation commands
- `cd App && xcodegen` (new source files require project regeneration per AGENTS.md), then `make build` and `make test`.
- `swiftformat --lint .` and `swiftlint` must be clean before commit.

## Acceptance criteria
- AC1 (DashboardView.swift): with a connected device, the Dashboard tab renders only Heart Rate and Trends sections; rendering "Battery", "Sync Pipeline", or a Sync/Disconnect toolbar button on the Dashboard tab fails it.
- AC2 (ContentView.swift, AppTab.swift): Settings is a TabView tab tagged `.settings` and no toolbar "Settings" NavigationLink exists; a top-bar trailing Settings link fails it.
- AC3 (ContentView.swift + DeviceRegistrationViewModel): with `hasRegisteredDevice` false the TabView contains a Scan tab; with true it does not; after connect→disconnect the Scan tab does not reappear. A Scan tab visible while registered fails it.
- AC4 (SettingsView.swift): from the Settings tab a user can reach ScanView ("Change Device") and trigger Sync/Disconnect; absence of either fails it.
- AC5 (DashboardView.swift): a registered-but-disconnected user sees an "Open Settings" path, not a reference to the Scan tab; copy telling the user to use the Scan tab fails it.
- AC6 (DeviceRegistrationStore.swift): `hasRegisteredDevice` is true in UserDefaults after a first successful connection and remains true after disconnect; a flag cleared on disconnect fails it.

## Out of scope (recorded as findings, not blockers)
- No "Forget Device"/reset-registration UI: once registered, the Scan tab can never reappear (finding F2). A future follow-up should add an explicit forget action that clears `hasRegisteredDevice`.
- DashboardViewModel keeps its name though it now also serves Settings (finding F4); renaming deferred to avoid churn in tests and wiring.
