# Plan

**Feature: Dashboard-first app launch with synced health stats on the dashboard**

Status: planning complete. Date: 2026-12-20.

## Confirmed decisions (user interview, this route)

1. **Navigation (Q1, settles R1):** the root view becomes a `TabView` with two tabs — Dashboard (default selected tab) and Scan. The app no longer falls back to `ScanView` as the launch screen.
2. **Empty state:** when no device is connected, the Dashboard tab renders an empty state that names the Scan tab, instead of device rows.
3. **Live heart rate (Q2, settles R2):** out of scope for this plan. The dashboard shows the most recent heart rate from already-synced monitoring data (`ActivitySample.heartRate`), labeled as the last-synced value with its sample timestamp. Live BLE realtime streaming (`CommunicatorService.realtimeHeartRate` and siblings) stays unchecked Phase 6 backlog and will be implemented in a separate branch/route. This plan contains no GFDI realtime protocol work.
4. **Graphs (Q3, settles R4):** exactly two charts with fixed ranges, no range picker: (a) a heart-rate history line chart from `ActivitySample.heartRate` over the last 24 hours; (b) daily activity-totals bar charts (steps and calories) from `ActivitySample` over the last 7 calendar days. The graphs live on the Dashboard tab, per the original request.
5. **Last sync timestamp (R3):** already implemented via `Device.lastSyncDate`; this plan keeps the existing row and guards it against regression. No new persistence work.

## Current state (verified in the worktree)

| Piece | Location | State |
|---|---|---|
| Root view switching Scan/Dashboard | `App/GarminSyncIos/Presentation/ContentView.swift` | Shows `ScanView` when `connectedDevice == nil`, else `DashboardView` |
| Dashboard rows (device, battery, last sync, pipeline, files) | `App/GarminSyncIos/Presentation/Features/Dashboard/DashboardView.swift` | Exists, wired |
| Dashboard state publishers | `App/GarminSyncIos/Domain/UseCases/DashboardStateUseCase.swift` + `DashboardViewModel.swift` | Exists, Combine-based |
| Last sync / battery persistence | `App/GarminSyncIos/Data/SyncPersistenceService.swift` (`persistedStats`, `recordSync`) via `GarminFileSyncService.lastSyncDateSubject` | Exists |
| Synced samples storage | `Sources/Persistence/ActivitySample.swift` (timestamp, heartRate, calories, steps, distance, …, device relationship), `ActivityRecord.swift`, `Workout.swift` | Exists, populated by `SyncPersistenceService.persist` after each downloaded FIT file |
| Realtime service IDs | `Sources/GarminCore/CommunicatorService.swift` | Enum cases only; no realtime protocol implemented (out of scope here) |
| Deployment target | `App/project.yml` | iOS 17.0 — SwiftData and SwiftUI `Chart` available |

## Proposed changes

### Navigation (R1)

1. `App/GarminSyncIos/Presentation/ContentView.swift`: replace the `Group` if/else with a `TabView`. Tab 1 "Dashboard" (default selection) hosts `DashboardView`; tab 2 "Scan" hosts `ScanView`. The Settings toolbar item stays. The selected tab is held in `@State` in `ContentView` and passed to `DashboardView` as a binding so the empty state can offer a "Scan for devices" action that switches to the Scan tab.
2. `App/GarminSyncIos/Presentation/Features/Dashboard/DashboardView.swift`: when `viewModel.connectedDevice == nil`, render an empty state (message that no watch is connected plus a button that switches to the Scan tab via the binding). When a device is connected, render the existing sections plus the new heart-rate and charts sections below them.
3. `App/GarminSyncIos/Presentation/Features/Scan/ScanView.swift`: unchanged; it keeps working as the Scan tab content. After a successful connect, the existing `connectedDevice` publisher populates the Dashboard tab.

### Heart rate and graphs data (R2, R4)

New Domain types, following the existing `DashboardStateUseCase.swift` pattern (snapshot struct + protocol + use case in one file):

1. `App/GarminSyncIos/Domain/Entities/HeartRatePoint.swift`: `HeartRatePoint(timestamp: Date, heartRate: Int)`.
2. `App/GarminSyncIos/Domain/Entities/DailyActivityTotal.swift`: `DailyActivityTotal(date: Date, steps: Int?, calories: Double?)` — `date` is the calendar day (start of day).
3. `App/GarminSyncIos/Domain/Repositories/HealthStatsRepository.swift`: protocol `HealthStatsRepository` with three async fetch methods — `latestHeartRate(deviceId:) -> HeartRatePoint?`, `heartRateHistory(deviceId:since:) -> [HeartRatePoint]`, `dailyActivityTotals(deviceId:since:) -> [DailyActivityTotal]`.
4. `App/GarminSyncIos/Domain/UseCases/DashboardHealthStats.swift`: `DashboardHealthStatsSnapshot` (`lastHeartRate: HeartRatePoint?`, `heartRateHistory: [HeartRatePoint]`, `dailyActivity: [DailyActivityTotal]`), protocol `DashboardHealthStatsUseCaseProtocol` with `execute(deviceId:now:) async -> DashboardHealthStatsSnapshot`, and use case `DashboardHealthStats` that computes the windows (`now` minus 24 hours for heart rate, start of the day 6 days before `now` for daily totals) and composes the three repository calls. View models never touch repositories directly.

New Data implementation:

1. `App/GarminSyncIos/Data/SyncPersistenceService+HealthStats.swift`: `extension SyncPersistenceService: HealthStatsRepository` implementing the three fetches against the existing `modelContext`: latest heart rate = the `ActivitySample` for the device with the greatest `timestamp` among samples with non-nil `heartRate`; heart-rate history = all samples with non-nil `heartRate` and `timestamp >= since`, ascending; daily totals = for each calendar day in the window, the maximum `steps` and `calories` among that day's samples (Garmin monitoring samples carry cumulative daily counters, so the day's total is the latest/largest value of the day, not a sum). All queries filter by the device relationship's `deviceId`. Fetch failures return empty results (no throwing to the UI).
2. `App/GarminSyncIos/Data/NullHealthStatsRepository.swift`: `NullHealthStatsRepository` returning empty results, used when the SwiftData persistence service is unavailable (mirrors the `#available(iOS 17, *)` wiring pattern in `GarminSyncIosApp.swift`).

Presentation:

1. `App/GarminSyncIos/Presentation/Features/Dashboard/DashboardChartsView.swift` (new): the "Heart Rate (last 24 h)" `Chart` with a `LineMark` over `heartRateHistory`, and the "Activity (last 7 days)" bar charts with `BarMark`s for daily steps and daily calories over `dailyActivity`. Each chart renders a "No synced data yet" placeholder when its series is empty. Charts carry accessibility labels summarizing the series.
2. `App/GarminSyncIos/Presentation/Features/Dashboard/DashboardView.swift`: new "Heart Rate" section showing `lastHeartRate` as a value plus its sample timestamp, labeled as the last-synced value (e.g. "Last synced HR: 132 bpm at …"); embeds `DashboardChartsView` in a "Trends" section when a device is connected.
3. `App/GarminSyncIos/Presentation/Features/Dashboard/DashboardViewModel.swift`: new `@Published` properties `lastHeartRate`, `heartRateHistory`, `dailyActivity`; loads the snapshot via `DashboardHealthStatsUseCaseProtocol` in a `Task` when `connectedDevice` changes, on appear, and when the sync pipeline reaches `.completed` (new samples were just persisted); clears stats when the device disconnects.
4. `App/GarminSyncIos/GarminSyncIosApp.swift`: wires `SyncPersistenceService` (or `NullHealthStatsRepository`) into `DashboardHealthStats` and injects the use case into `DashboardViewModel`.

### Explicitly out of scope

1. BLE realtime streaming of any metric (Phase 6 backlog; separate branch/route per decision Q2).
2. New SwiftData models or schema migrations — queries only against existing models.
3. Range pickers, additional chart series, workout-record (`ActivityRecord`) charts.
4. Changes to `ROADMAP.md` (orchestrator-owned index); Phase 6 realtime stays unchecked.

## Affected files

| Path | Change |
|---|---|
| `App/GarminSyncIos/Presentation/ContentView.swift` | Modify: TabView root, Dashboard default tab |
| `App/GarminSyncIos/Presentation/Features/Dashboard/DashboardView.swift` | Modify: empty state, heart-rate section, charts section |
| `App/GarminSyncIos/Presentation/Features/Dashboard/DashboardViewModel.swift` | Modify: stats published properties and reload logic |
| `App/GarminSyncIos/Presentation/Features/Dashboard/DashboardChartsView.swift` | New |
| `App/GarminSyncIos/Domain/Entities/HeartRatePoint.swift` | New |
| `App/GarminSyncIos/Domain/Entities/DailyActivityTotal.swift` | New |
| `App/GarminSyncIos/Domain/Repositories/HealthStatsRepository.swift` | New |
| `App/GarminSyncIos/Domain/UseCases/DashboardHealthStats.swift` | New |
| `App/GarminSyncIos/Data/SyncPersistenceService+HealthStats.swift` | New |
| `App/GarminSyncIos/Data/NullHealthStatsRepository.swift` | New |
| `App/GarminSyncIos/GarminSyncIosApp.swift` | Modify: wiring |
| `App/GarminSyncIosTests/Stubs/StubHealthStatsRepository.swift` | New |
| `App/GarminSyncIosTests/Stubs/StubDashboardHealthStatsUseCase.swift` | New |
| `App/GarminSyncIosTests/Domain/DashboardHealthStatsTests.swift` | New |
| `App/GarminSyncIosTests/Data/HealthStatsRepositoryTests.swift` | New |
| `App/GarminSyncIosTests/Presentation/DashboardViewModelTests.swift` | Modify: stats loading, empty state, reload triggers |

No `App/project.yml` change is needed (XcodeGen scans the source folder); run `make configure` after adding files so the generated project picks them up.

## Data and control flow

1. App launch: `GarminSyncIosApp` builds repositories, use cases, and view models as today, plus `DashboardHealthStats`. `ContentView` shows the `TabView` with the Dashboard tab selected.
2. Dashboard tab, no device: `DashboardViewModel.connectedDevice == nil` drives the empty state; the "Scan for devices" button switches the tab selection to Scan.
3. Scan tab: user connects; `BLEGarminRepository.connectedDeviceSubject` fires; `DashboardViewModel` receives the device through the existing `DashboardStateUseCase` publishers.
4. Stats load: on device change / appear / pipeline `.completed`, `DashboardViewModel` calls `DashboardHealthStats.execute(deviceId:now:)`; the use case computes the 24 h and 7 d windows and calls `HealthStatsRepository`; `SyncPersistenceService` fetches from SwiftData and returns points/totals; the snapshot is published to the view model, which renders the heart-rate row and `DashboardChartsView`.
5. Sync: after each downloaded FIT file, `SyncPersistenceService.persist` writes new `ActivitySample` rows; when the pipeline reaches `.completed` the dashboard reloads the stats, so the charts reflect the new sync without an app restart.

## Interfaces and contracts

| Type | Contract |
|---|---|
| `HealthStatsRepository` (Domain) | `latestHeartRate(deviceId:) async -> HeartRatePoint?`; `heartRateHistory(deviceId:since:) async -> [HeartRatePoint]`; `dailyActivityTotals(deviceId:since:) async -> [DailyActivityTotal]`; non-throwing, empty results on failure |
| `DashboardHealthStatsUseCaseProtocol` (Domain) | `execute(deviceId: String, now: Date) async -> DashboardHealthStatsSnapshot` |
| `DashboardHealthStatsSnapshot` (Domain) | `lastHeartRate`, `heartRateHistory` (≤ 24 h window, ascending), `dailyActivity` (≤ 7 calendar days) |
| `DashboardViewModel` (Presentation) | gains `lastHeartRate`, `heartRateHistory`, `dailyActivity`; reloads on device change, appear, and pipeline `.completed` |

## State transitions

1. Launch → TabView, Dashboard tab selected, empty state if no device.
2. Empty state → (user opens Scan tab, connects) → device publisher fires → full dashboard with stats loaded.
3. Connected → sync completes (`.completed`) → stats reload with newly persisted samples.
4. Connected → disconnect → `connectedDevice` nil → empty state; stats cleared.
5. Any state → SwiftData fetch failure → empty snapshot → placeholder rows, no crash.

## Error handling

1. SwiftData fetch failures are swallowed into empty results at the repository boundary (`SyncPersistenceService+HealthStats.swift`); the UI shows the "No synced data yet" placeholders. No new alert surface is introduced for stats.
2. Existing connection/sync error alerts in `DashboardView` are unchanged.
3. `ModelContainer` creation failure behavior (`fatalError` in `SyncPersistenceService.init`) is unchanged and out of scope.

## Security, privacy, accessibility

1. Security/privacy: no new data leaves the device; no new permissions, entitlements, or network use. HealthKit export flow unchanged.
2. Accessibility: each chart in `DashboardChartsView` gets an accessibility label summarizing its series and range; the heart-rate row and empty states use standard text so VoiceOver reads them; bar charts additionally expose the daily values as accessibility elements.

## Migrations, rollback, compatibility

1. No SwiftData schema change: no new `@Model` types, no `PersistenceMigrationPlan` change. Rollback is a pure revert of the listed files; existing persisted data is untouched.
2. Compatibility: deployment target iOS 17.0 already guarantees SwiftData and SwiftUI `Chart`; the `#available(iOS 17, *)` / `NullHealthStatsRepository` wiring keeps the existing compile-guard pattern.

## Testing and validation

1. `App/GarminSyncIosTests/Domain/DashboardHealthStatsTests.swift` (with `StubHealthStatsRepository.swift`): 24 h window filtering, 7-calendar-day window filtering, latest-heart-rate selection (skips samples with nil heart rate), empty repository results produce an empty snapshot.
2. `App/GarminSyncIosTests/Data/HealthStatsRepositoryTests.swift`: fetches against an in-memory `ModelContainer` — per-device isolation, ascending history order, daily totals take the day's maximum cumulative value.
3. `App/GarminSyncIosTests/Presentation/DashboardViewModelTests.swift` (with `StubDashboardHealthStatsUseCase.swift`): stats published when loaded, placeholders when empty, reload on device change and on pipeline `.completed`, stats cleared on disconnect.
4. Validation commands (per AGENTS.md, Xcode MCP tools preferred over `xcodebuild`): `make configure`, `make build`, `make test`, `swiftformat --lint .`, `swiftlint`.

## Documentation

The document stage may update `docs/ARCHITECTURE.md` (App architecture section) at concept level only: that the app opens on a dashboard tab and that the dashboard visualizes synced health data. No file inventories, symbol names, or wiring details go into `docs/`.

## Assumptions

1. Garmin monitoring FIT samples carry `steps`/`calories` as cumulative daily counters (per the FIT Monitoring message semantics); the daily total is therefore the maximum value of each calendar day, not a sum. The builder verifies this against an existing Gadgetbridge monitoring fixture in `FitMonitoringParser` tests; if the fixtures show per-interval values, daily totals become a sum and this assumption is escalated back.
2. "Last 24 hours" and "last 7 calendar days" are computed against `now` at fetch time; no range picker exists, per decision Q3.
3. The Dashboard tab keeps all existing sections (device, status, pipeline, files) above the new heart-rate and trends sections; the dashboard becomes a scrollable list.

## Acceptance criteria

- R1: `ContentView` (`App/GarminSyncIos/Presentation/ContentView.swift`) presents a `TabView` with the Dashboard tab selected by default and the Scan tab second; a launch that shows `ScanView` before any tab selection fails this criterion.
- R1: `DashboardView` (`App/GarminSyncIos/Presentation/Features/Dashboard/DashboardView.swift`) renders an empty state that names the Scan tab when `connectedDevice` is nil; a Dashboard tab that renders device rows with no connected device fails this criterion.
- R2: `DashboardView` shows the most recent synced heart rate with its sample timestamp from `DashboardHealthStatsSnapshot.lastHeartRate` (`App/GarminSyncIos/Domain/UseCases/DashboardHealthStats.swift`); a build that shows no heart-rate value or omits the sample timestamp fails this criterion.
- R2: The heart-rate value comes only from SwiftData `ActivitySample` queries in `SyncPersistenceService+HealthStats.swift` (`App/GarminSyncIos/Data/`); any use of the BLE realtime services (`Sources/GarminCore/CommunicatorService.swift`) fails this criterion.
- R3: The Status section of `DashboardView` keeps the last-sync row bound to `GarminFileSyncService.lastSyncDate` (`App/GarminSyncIos/Data/GarminFileSyncService.swift`); a dashboard without a last-sync row fails this criterion.
- R4: A line chart of the last 24 hours of `ActivitySample.heartRate` renders in `DashboardChartsView` (`App/GarminSyncIos/Presentation/Features/Dashboard/DashboardChartsView.swift`) from `DashboardHealthStatsSnapshot.heartRateHistory`; a dashboard without the heart-rate chart fails this criterion.
- R4: Bar charts of daily steps and daily calories for the last 7 days render in `DashboardChartsView` from `DashboardHealthStatsSnapshot.dailyActivity`; a dashboard without the activity charts fails this criterion.
- R4: `DashboardHealthStats` (`App/GarminSyncIos/Domain/UseCases/DashboardHealthStats.swift`) restricts `heartRateHistory` to samples within the last 24 hours and `dailyActivity` to the last 7 calendar days; samples outside those windows appearing in the charts fail this criterion.
- R4: With a connected device but no synced samples, `DashboardView` shows a "No synced data yet" placeholder in place of each chart; a blank chart area fails this criterion.
- `DashboardViewModel` (`App/GarminSyncIos/Presentation/Features/Dashboard/DashboardViewModel.swift`) reloads the health stats when the connected device changes and when the sync pipeline reaches `.completed`; stats that stay stale after a new sync fail this criterion.
- On a SwiftData fetch failure, the queries in `SyncPersistenceService+HealthStats.swift` (`App/GarminSyncIos/Data/`) return empty results so `DashboardView` shows its placeholder rows; a crash or a blank chart on fetch failure fails this criterion.
- `App/GarminSyncIosTests/Domain/DashboardHealthStatsTests.swift` and `App/GarminSyncIosTests/Data/HealthStatsRepositoryTests.swift` cover the 24-hour window, the 7-day window, latest-heart-rate selection, and per-device isolation with `StubHealthStatsRepository.swift`; a window or isolation rule without a test fails this criterion.

## Owning paths

| Requirement | Owning paths |
|---|---|
| R1 | `App/GarminSyncIos/Presentation/ContentView.swift`, `App/GarminSyncIos/Presentation/Features/Dashboard/DashboardView.swift` |
| R2 | `App/GarminSyncIos/Domain/UseCases/DashboardHealthStats.swift`, `App/GarminSyncIos/Data/SyncPersistenceService+HealthStats.swift`, `App/GarminSyncIos/Presentation/Features/Dashboard/DashboardView.swift` |
| R3 | `App/GarminSyncIos/Data/GarminFileSyncService.swift`, `App/GarminSyncIos/Presentation/Features/Dashboard/DashboardView.swift` |
| R4 | `App/GarminSyncIos/Domain/UseCases/DashboardHealthStats.swift`, `App/GarminSyncIos/Data/SyncPersistenceService+HealthStats.swift`, `App/GarminSyncIos/Presentation/Features/Dashboard/DashboardChartsView.swift` |
