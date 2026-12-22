# Plan

Cross-cutting refactoring: move business/data logic from SwiftUI views into per-screen ViewModels, following the P13 pattern (disabled-state predicates moved from `SyncSettingsView` to the ViewModel in commit dd75868). Views keep pure presentation (colors, icons, layout, chart rendering); screens are renamed `*View` → `*Screen` and moved into a `Screens` folder.

## Confirmed user decisions

| # | Decision |
|---|----------|
| Q1 | Only full-page screens get ViewModels (not components or sub-views). Rename Views to Screens (e.g. `SyncSettingsView` → `SyncSettingsScreen`) and move screens to a Screens folder. Complex views need ViewModels. |
| Q2 | Dedicated ViewModels for the complex detail screens: `SleepDetailScreen`, `StressDetailScreen`, `ActivityDetailScreen`. |
| Q3 | No ViewModel is shared across multiple screens. Each screen has its own dedicated ViewModel. `DeviceViewModel` (currently shared by Dashboard, Sync Settings, Device Settings, Settings, Debug Settings) is split so each screen gets its own ViewModel. `DashboardView` gets its own ViewModel. |
| Q4 | A `formatters` folder holds pure formatters (dates, durations, numbers); a `mapping` folder holds all mappers (battery symbol, stress category, HRV status, etc.). ViewModels use these shared helpers. |
| Q5 | The plan is written to `docs/roadmaps/viewmodel-logic-plan.md`. |

## Target structure

| Current | New |
|---------|-----|
| `Presentation/Features/Dashboard/DashboardView.swift` | `Presentation/Screens/Dashboard/DashboardScreen.swift` |
| `Presentation/Features/Dashboard/ActivityDetailView.swift` | `Presentation/Screens/Dashboard/ActivityDetailScreen.swift` |
| `Presentation/Features/Dashboard/BodyBatteryDetailView.swift` | `Presentation/Screens/Dashboard/BodyBatteryDetailScreen.swift` |
| `Presentation/Features/Dashboard/HeartRateDetailView.swift` | `Presentation/Screens/Dashboard/HeartRateDetailScreen.swift` |
| `Presentation/Features/Dashboard/HrvDetailView.swift` | `Presentation/Screens/Dashboard/HrvDetailScreen.swift` |
| `Presentation/Features/Dashboard/SleepDetailView.swift` | `Presentation/Screens/Dashboard/SleepDetailScreen.swift` |
| `Presentation/Features/Dashboard/StressDetailView.swift` | `Presentation/Screens/Dashboard/StressDetailScreen.swift` |
| `Presentation/Features/Insights/InsightsView.swift` | `Presentation/Screens/Insights/InsightsScreen.swift` |
| `Presentation/Features/Insights/ReadinessDetailView.swift` | `Presentation/Screens/Insights/ReadinessDetailScreen.swift` |
| `Presentation/Features/Insights/TrainingLoadDetailView.swift` | `Presentation/Screens/Insights/TrainingLoadDetailScreen.swift` |
| `Presentation/Features/Insights/DeepSleepDetailView.swift` | `Presentation/Screens/Insights/DeepSleepDetailScreen.swift` |
| `Presentation/Features/Insights/IntensityDetailView.swift` | `Presentation/Screens/Insights/IntensityDetailScreen.swift` |
| `Presentation/Features/Insights/RecoveryDetailView.swift` | `Presentation/Screens/Insights/RecoveryDetailScreen.swift` |
| `Presentation/Features/Insights/RemTrendDetailView.swift` | `Presentation/Screens/Insights/RemTrendDetailScreen.swift` |
| `Presentation/Features/Live/LiveView.swift` | `Presentation/Screens/Live/LiveScreen.swift` |
| `Presentation/Features/Scan/ScanView.swift` | `Presentation/Screens/Scan/ScanScreen.swift` |
| `Presentation/Features/Settings/SettingsView.swift` | `Presentation/Screens/Settings/SettingsScreen.swift` |
| `Presentation/Features/Settings/DeviceSettingsView.swift` | `Presentation/Screens/Settings/DeviceSettingsScreen.swift` |
| `Presentation/Features/Settings/SyncSettingsView.swift` | `Presentation/Screens/Settings/SyncSettingsScreen.swift` |
| `Presentation/Features/Settings/ConnectionSettingsView.swift` | `Presentation/Screens/Settings/ConnectionSettingsScreen.swift` |
| `Presentation/Features/Settings/DebugSettingsView.swift` | `Presentation/Screens/Settings/DebugSettingsScreen.swift` |
| `Presentation/Features/Settings/AboutSettingsView.swift` | `Presentation/Screens/Settings/AboutSettingsScreen.swift` |
| `Presentation/Features/Dashboard/DeviceViewModel.swift` | Deleted — members distributed (see split table) |
| `Presentation/Features/Insights/InsightsViewModel.swift` | `Presentation/ViewModels/InsightsScreenViewModel.swift` (renamed) |
| `Presentation/Features/Live/LiveViewModel.swift` | `Presentation/ViewModels/LiveScreenViewModel.swift` (renamed) |
| `Presentation/Features/Scan/ScanViewModel.swift` | `Presentation/ViewModels/ScanScreenViewModel.swift` (renamed) |
| (new) | `Presentation/ViewModels/DashboardScreenViewModel.swift` |
| (new) | `Presentation/ViewModels/SyncSettingsScreenViewModel.swift` |
| (new) | `Presentation/ViewModels/DeviceSettingsScreenViewModel.swift` |
| (new, DEBUG only) | `Presentation/ViewModels/DebugSettingsScreenViewModel.swift` |
| (new) | `Presentation/ViewModels/ActivityDetailScreenViewModel.swift` |
| (new) | `Presentation/ViewModels/SleepDetailScreenViewModel.swift` |
| (new) | `Presentation/ViewModels/StressDetailScreenViewModel.swift` |
| (new) | `Presentation/ViewModels/BodyBatteryDetailScreenViewModel.swift` |
| (new) | `Presentation/ViewModels/HeartRateDetailScreenViewModel.swift` |
| (new) | `Presentation/ViewModels/HrvDetailScreenViewModel.swift` |
| (new) | `Presentation/Formatters/DateFormatters.swift`, `DurationFormatters.swift`, `NumberFormatters.swift` |
| (new) | `Presentation/Mapping/BatterySymbolMapper.swift`, `StressCategoryMapper.swift`, `HrvStatusMapper.swift`, `AcwrBandMapper.swift`, `WeeklySuggestionMapper.swift`, `SignalStrengthMapper.swift`, `ConnectionStateMapper.swift` |

Unchanged: `Presentation/Components/` (cards, charts, rings, range switcher — sub-views stay per Q1), `Presentation/Common/`, `Presentation/ContentView.swift` (app root, not a screen), `Presentation/AppTab.swift`, `Presentation/DeviceRegistrationViewModel.swift` (app-level registration gate, not a screen ViewModel), `GarminSyncIosApp.swift` (wiring only).

Screens without logic and therefore without a ViewModel: `SettingsScreen` (pure navigation container plus the accent-color picker binding), `ConnectionSettingsScreen` (`@AppStorage` toggle bindings only), `AboutSettingsScreen` (trivial `Bundle` version read), and the six Insights detail screens (`ReadinessDetailScreen`, `TrainingLoadDetailScreen`, `DeepSleepDetailScreen`, `IntensityDetailScreen`, `RecoveryDetailScreen`, `RemTrendDetailScreen` — they receive their data as `let` properties from `InsightsScreen` and hold no state or loading logic).

## DeviceViewModel split

Feasibility verified: every repository publisher is a multicast `CurrentValueSubject`/`PassthroughSubject` (`BLEGarminRepository.swift`, `GarminFileSyncService.swift`), and `DashboardStateUseCase.execute()` is a pure factory (`DashboardStateUseCase.swift`), so any number of ViewModels can each call `execute()` and subscribe independently. `SyncPipelineUseCase.progress` is likewise a multicast `CurrentValueSubject`.

| DeviceViewModel member | Destination |
|------------------------|-------------|
| `connectionState`, `connectedDevice`, `errorMessage`, `batteryLevel`, `lastSyncDate`, `discoveredFiles` (state subscriptions) | Each new screen ViewModel subscribes via its own `DashboardStateUseCase.execute()` snapshot |
| `pipelineProgress`, `isSyncBusy`, `syncDisabled`, `stopDisabled`, `sync()`, `stopSync()`, `resetSyncedFlags()` | `SyncSettingsScreenViewModel`; `DashboardScreenViewModel` keeps its own `isSyncBusy`/`syncDisabled`/`sync()` for the toolbar (subscribes to the same multicast `syncPipeline.progress`) |
| `myDayStats`, `lastHeartRate`, `dailyActivity`, `loadHealthStats()` | `DashboardScreenViewModel` |
| `disconnect()` | `DeviceSettingsScreenViewModel` |
| `dismissError()` | `DashboardScreenViewModel` (the app-root `ContentView` error alert binds to it) |
| `loadGraphSeries(metric:range:now:)` | Removed — each detail screen ViewModel injects `graphSeriesUseCase` directly |
| `heartRateHistory`, `isLiveMetricsActive`, `startLiveMetrics()`, `stopLiveMetrics()` | Dropped — verified no view reads them; `LiveScreenViewModel` owns live metrics through its own repository |

## Logic moved per screen

| Screen | Logic moved to its ViewModel | Shared helpers used |
|--------|------------------------------|---------------------|
| `DashboardScreen` | `latestActivityTotal`, `stageSummary(for:)`, toolbar `syncDisabled`, `loadHealthStats()`, `errorMessage`/`dismissError()` | `StressCategoryMapper`, `HrvStatusMapper`, `BatterySymbolMapper`, `DateFormatters`, `NumberFormatters`, `DurationFormatters` |
| `SyncSettingsScreen` | `pipelineStatusText`, `currentStepIndex`, `stepState(for:)`, `lastSyncText`, `syncDisabled`/`stopDisabled`/`isSyncBusy` | `DateFormatters` (last-sync date) |
| `DeviceSettingsScreen` | `deviceName`, `deviceUUID`, `connectionStatus`, `batteryText`, `disconnect()`, `forgetDevice()` | `ConnectionStateMapper` (status label + badge color), `BatterySymbolMapper` |
| `DebugSettingsScreen` (DEBUG) | `debugLoggingEnabled` (published, writes `DebugLogRecorder.shared.isEnabled` and `UserDefaults`), `insertExampleData()`, `clearStore()`, `feedbackMessage`, `canInsertExampleData` | — |
| `DashboardScreen` → detail navigation | Passes each detail screen's ViewModel to its `NavigationLink` destination (replaces the `loadSeries` closure and data-slice parameters) | — |
| `ActivityDetailScreen` | `selectedRange`, per-metric `series` loading, `latestActivityTotal`, `activityRings`, `intensiveMinutes(for:)`, `barPoints(for:)` | `DateFormatters`, `NumberFormatters`, `DurationFormatters` |
| `SleepDetailScreen` | `selectedRange`, `series` loading, `selectedBlock`/`selectedBar`, hypnogram `blocks(for:nightStart:span:width:)`, `hourTicks(nightStart:nightEnd:)`, `xFraction`, `sleepBars`/`monthlyBars` aggregation, averages and stage averages, `blockCaption`/`barCaption` | `DateFormatters`, `DurationFormatters` |
| `StressDetailScreen` | `selectedDate` navigation (`shiftDay(by:)`), `selectedRange`, `series` loading, `samples(for:)`, `deriveDayStats(samples:)` (Rest/Low/Medium/High bucketing with the >15-minute unmeasurable rule), `summarySentence`, `timelinePoints` | `StressCategoryMapper`, `DateFormatters`, `DurationFormatters` |
| `BodyBatteryDetailScreen` | `selectedRange`, `series` loading, `chartPoints`, current-level loading | `BatterySymbolMapper` |
| `HeartRateDetailScreen` | `selectedRange`, `series` loading, `chartPoints`, sample-date loading | `DateFormatters` |
| `HrvDetailScreen` | `selectedRange`, `series` loading, `chartPoints`, `referenceBand` | `HrvStatusMapper`, `NumberFormatters` |
| `ScanScreen` | Lifecycle decisions via `appear()`/`disappear()`: auto-start scanning when Bluetooth powers on, stop scanning and reconnect-to-last-device on disappear, restart scanning when the connection drops | `SignalStrengthMapper` (RSSI tint) |
| `InsightsScreen` | Existing `InsightsViewModel` load logic (renamed `InsightsScreenViewModel`) | `AcwrBandMapper`, `WeeklySuggestionMapper` |
| `LiveScreen` | Existing `LiveViewModel` (renamed `LiveScreenViewModel`); already dedicated | — |

Pure presentation that stays in the screens: all colors/tints applied at render time, SF Symbol names, layout, `PipelineStepView` rendering of a `StepState`, chart components, placeholder cards, and the insights card string construction.

## Formatters and mapping folders

`Presentation/Formatters/` — pure formatting functions, no state:

| File | Contents (variants preserved exactly per current call site) |
|------|-------------------------------------------------------------|
| `DateFormatters.swift` | short date-time ("MMM d, HH:mm"), header date ("MMM d"), medium+short (last sync), night range, range label ("MMM d – MMM d"), hour label ("H'h'"), time of day ("HH:mm"), day title ("EEEE, MMMM d"), bar-caption dates |
| `DurationFormatters.swift` | `long` ("7 hr 33 min"), `detailed` ("1h 05m"), `compact` ("1h12m") — the three variants currently duplicated across `SleepDetailView`, `StressDetailView`, `DashboardView` |
| `NumberFormatters.swift` | decimal with 1 fraction digit, integer, decimal with 0 fraction digits |

`Presentation/Mapping/` — stateless enum/number → presentation-value mappers shared by two or more screens:

| File | Contents |
|------|----------|
| `BatterySymbolMapper.swift` | `batterySymbol(for level: Int)` (currently duplicated in `DeviceSettingsView`, `BodyBatteryDetailView`, `DashboardView`) |
| `StressCategoryMapper.swift` | category label and color for a stress score (Rest 0-25 / Low 26-50 / Medium 51-75 / High 76-100; currently in `StressDetailView` and `DashboardView`) |
| `HrvStatusMapper.swift` | HRV status vs baseline, detailed variant ("low (below baseline)") and short variant ("low") matching the current strings in `HrvDetailView` and `DashboardView` |
| `AcwrBandMapper.swift` | `AcwrBand` → label (currently in `InsightsView` and `TrainingLoadDetailView`) |
| `WeeklySuggestionMapper.swift` | `WeeklySuggestion` → label (currently in `InsightsView`) |
| `SignalStrengthMapper.swift` | RSSI → badge tint (currently in `ScanView`) |
| `ConnectionStateMapper.swift` | connection state → status label and badge color (currently in `DeviceSettingsView`) |

## Wiring

| Caller | Action |
|--------|--------|
| `GarminSyncIosApp` | Constructs every screen ViewModel and passes them to `ContentView`, matching the current app-owned ViewModel pattern. |
| `ContentView` | Passes each tab screen its own ViewModel: `DashboardScreenViewModel` → `DashboardScreen`, `InsightsScreenViewModel` → `InsightsScreen`, the settings child ViewModels → `SettingsScreen`, and `ScanScreenViewModel` → the onboarding `ScanScreen`. |
| `SettingsScreen` | Passes each child screen its own ViewModel (`DeviceSettingsScreenViewModel`, `SyncSettingsScreenViewModel`, `DebugSettingsScreenViewModel`); it needs no ViewModel of its own. |
| `DashboardScreen` | Receives the six detail-screen ViewModels and passes each to its `NavigationLink` destination, replacing the current `loadSeries` closure and data-slice parameters. |
| `DeviceSettingsScreen` | Receives `ScanScreenViewModel` for its Scan navigation destination; `DeviceSettingsScreenViewModel` injects `forgetDeviceUseCase` directly, replacing `registrationViewModel.forgetDevice()`. |
| `DebugSettingsScreenViewModel` | Receives a `reloadStats` closure that captures `DashboardScreenViewModel` and calls `loadHealthStats()`, replacing the current `dashboardViewModel.loadHealthStats()` calls after insert/clear. |
| Each detail-screen ViewModel | Loads its own data on `load()` (called from the screen's `.task`): it injects the use cases it needs (`DashboardStateUseCaseProtocol` for the connected device, plus `DashboardHealthStatsUseCaseProtocol`, `MyDayStatsUseCaseProtocol`, and/or `GraphSeriesUseCaseProtocol` per screen) instead of receiving data slices from `DashboardScreen`. |

## Assumptions (flagged for review)

| # | Assumption |
|---|------------|
| A1 | `ScanScreenViewModel` is one instance presented in two places (app onboarding in `ContentView` and the Device Settings destination). This is the same screen type, never shown simultaneously, so it does not violate the one-ViewModel-per-screen rule; creating two instances would duplicate scan state. |
| A2 | `BodyBatteryDetailScreen`, `HeartRateDetailScreen`, and `HrvDetailScreen` also get thin ViewModels. This is a consequence of removing the shared `loadGraphSeries` closure from `DeviceViewModel`: without a per-screen owner, their range state and loading would have nowhere to live. Their ViewModels are thin (range state + loading + point mapping). |
| A3 | The app root `ContentView` (not a screen) observes `DashboardScreenViewModel` for the global connection-error alert. |
| A4 | Existing ViewModels are renamed for naming consistency (`InsightsViewModel` → `InsightsScreenViewModel`, `LiveViewModel` → `LiveScreenViewModel`, `ScanViewModel` → `ScanScreenViewModel`); `DeviceRegistrationViewModel` keeps its name because it is app-level, not a screen ViewModel. |
| A5 | Duration formatter variants are preserved exactly per call site (`compact` "1h12m" in the dashboard sleep card, `detailed` "1h 05m" in sleep/stress captions, `long` "7 hr 33 min" in sleep headers) — no user-visible text changes. |
| A6 | `heartRateHistory`, `isLiveMetricsActive`, `startLiveMetrics()`, `stopLiveMetrics()` are dropped from the split because no view reads them (verified by search); live metrics remain owned by `LiveScreenViewModel`. |

## Acceptance criteria

- `Presentation/Screens/` contains every full-page screen renamed from `*View.swift` to `*Screen.swift`; if any `*View.swift` screen file remains under `Presentation/Screens/`, the rename is incomplete.
- `Presentation/ViewModels/DashboardScreenViewModel.swift` is observed only by `DashboardScreen` and the app-root `ContentView` error alert; if any other screen type observes it, the one-ViewModel-per-screen rule is violated.
- `App/GarminSyncIos/Presentation/Features/Dashboard/DeviceViewModel.swift` no longer exists; if the file still exists after the refactor, the split is incomplete.
- `Presentation/ViewModels/SleepDetailScreenViewModel.swift` owns the hypnogram derivation (`blocks(for:nightStart:span:width:)`, `hourTicks(nightStart:nightEnd:)`, `sleepBars`/`monthlyBars`, averages); if `SleepDetailScreen.swift` still contains any of those derivation functions, the logic stayed in the view.
- `Presentation/ViewModels/StressDetailScreenViewModel.swift` owns `deriveDayStats(samples:)` and `samples(for:)`; if `StressDetailScreen.swift` still buckets stress samples into Rest/Low/Medium/High durations, the derivation stayed in the view.
- `Presentation/ViewModels/ActivityDetailScreenViewModel.swift` owns `latestActivityTotal`, `activityRings`, and `intensiveMinutes(for:)`; if `ActivityDetailScreen.swift` still computes the latest activity day or the Move/Exercise rings, the derivation stayed in the view.
- `Presentation/ViewModels/DashboardScreenViewModel.swift` owns `latestActivityTotal`, `stageSummary(for:)`, and the toolbar `syncDisabled` state; if `DashboardScreen.swift` still computes the latest activity day or the sleep stage summary string, the derivation stayed in the view.
- `Presentation/ViewModels/SyncSettingsScreenViewModel.swift` owns `pipelineStatusText`, `currentStepIndex`, and `stepState(for:)`; if `SyncSettingsScreen.swift` still maps `pipelineProgress.stage` to step states or status text, the logic stayed in the view.
- `Presentation/ViewModels/DeviceSettingsScreenViewModel.swift` owns `deviceName`, `deviceUUID`, `connectionStatus`, and `batteryText`; if `DeviceSettingsScreen.swift` still derives the device name, UUID, status text, or battery text, the logic stayed in the view.
- `Presentation/ViewModels/DebugSettingsScreenViewModel.swift` (DEBUG only) owns `insertExampleData()`, `clearStore()`, and `feedbackMessage`; if `DebugSettingsScreen.swift` still calls `persistenceService.insertExampleDataForRegisteredDevice()` or `clearAllData()` directly, the actions stayed in the view.
- `Presentation/ViewModels/ScanScreenViewModel.swift` owns the lifecycle decisions through `appear()`/`disappear()`; if `ScanScreen.swift` still contains the `onDisappear` reconnect condition (`connectedDevice == nil && wasScanning && hasLastKnownDevice`), the decision logic stayed in the view.
- No detail screen receives a `loadSeries` closure parameter; if `ActivityDetailScreen.swift`, `SleepDetailScreen.swift`, `StressDetailScreen.swift`, `BodyBatteryDetailScreen.swift`, `HeartRateDetailScreen.swift`, or `HrvDetailScreen.swift` still declares a `GraphSeriesLoader` parameter, the shared loader from the old `DeviceViewModel` was not removed.
- `Presentation/Formatters/DurationFormatters.swift` provides the `long`, `detailed`, and `compact` duration variants; if any screen still defines its own `formatDuration`-style function, duration formatting is duplicated.
- `Presentation/Formatters/DateFormatters.swift` and `Presentation/Formatters/NumberFormatters.swift` own the date and number formatting; if `DashboardScreen.swift`, `HeartRateDetailScreen.swift`, `SyncSettingsScreen.swift`, or `ActivityDetailScreen.swift` still constructs a `DateFormatter` or `NumberFormatter` inline, the formatter stayed in a view.
- `Presentation/Mapping/BatterySymbolMapper.swift` provides `batterySymbol(for:)`; if the battery-symbol switch appears in more than one of `DeviceSettingsScreenViewModel`, `BodyBatteryDetailScreenViewModel`, or `DashboardScreenViewModel`, the mapping is duplicated.
- `Presentation/Mapping/StressCategoryMapper.swift` provides the stress category label and color; if `StressDetailScreen.swift` or `DashboardScreen.swift` still switches on score ranges (`...25`, `26...50`, `51...75`) for category text or color, the mapping stayed in a view.
- `Presentation/Mapping/HrvStatusMapper.swift` provides the HRV status text in both variants; if `HrvDetailScreen.swift` or `DashboardScreen.swift` still compares `lastNightAverage` against `baselineBalancedLower`/`baselineBalancedUpper` inline, the business rule stayed in a view.
- `Presentation/Mapping/AcwrBandMapper.swift` and `Presentation/Mapping/WeeklySuggestionMapper.swift` own the band and suggestion labels; if `InsightsScreen.swift` or `TrainingLoadDetailScreen.swift` still switches over `AcwrBand` or `WeeklySuggestion`, the labels stayed in views.
- `App/GarminSyncIosTests/Presentation/DashboardScreenViewModelTests.swift`, `SyncSettingsScreenViewModelTests.swift`, and `DeviceSettingsScreenViewModelTests.swift` replace `DeviceViewModelTests.swift`; if `DeviceViewModelTests.swift` still exists, the test split is incomplete.
- `App/GarminSyncIosTests/Presentation/SleepDetailScreenViewModelTests.swift` covers the monthly stage aggregation and averages, and `StressDetailScreenViewModelTests.swift` covers `deriveDayStats` bucketing including the >15-minute unmeasurable rule; if either test file is missing, the moved derivation logic has no protection.
- `App/GarminSyncIosTests/Presentation/Formatters/` and `App/GarminSyncIosTests/Presentation/Mapping/` contain a test file for each formatter and mapper; if a formatter or mapper has no test file, it is unprotected.
- `swiftformat --lint .` and `swiftlint` report no violations introduced by the refactor, and the full test suite passes via `mcp_xcode.RunAllTests`; if the build fails or any pre-existing test fails after the refactor, the refactor broke observable behavior.

# Appendix

Non-criteria notes for the build stage:

- After adding or moving files under `App/GarminSyncIos/`, regenerate the Xcode project with `cd App && xcodegen` (or `make configure`); `App/project.yml` uses directory-based sources so new files are picked up automatically, but the generated `.xcodeproj` must be refreshed.
- Verification commands for the build/test stages: `swiftformat --lint .`, `swiftlint`, and `mcp_xcode.RunAllTests` (never `xcodebuild` directly, per `AGENTS.md`).
- Out of scope: domain/use-case layer changes, persistence changes, new features, and any change to user-visible strings other than relocating existing ones.
- Test mocks: the use-case protocols are `sourcery: AutoMockable`; regenerate mocks if the build requires it after protocol usage changes.
