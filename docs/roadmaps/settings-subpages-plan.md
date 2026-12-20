# Plan: settings-subpages

Restructure Settings into a menu plus four sub-pages, as separate files in App/GarminSyncIos/Presentation/Features/Settings/ (repo convention: one public type per file; this also eliminates the oversized SettingsView type body).

## Owning paths
- App/GarminSyncIos/Presentation/Features/Settings/SettingsView.swift (rewritten as menu)
- App/GarminSyncIos/Presentation/Features/Settings/DeviceSettingsView.swift (new)
- App/GarminSyncIos/Presentation/Features/Settings/SyncSettingsView.swift (new)
- App/GarminSyncIos/Presentation/Features/Settings/ConnectionSettingsView.swift (new)
- App/GarminSyncIos/Presentation/Features/Settings/AboutSettingsView.swift (new)
- App/GarminSyncIos/Presentation/ContentView.swift (error alert hoisted)

## Plan
1. SettingsView.swift becomes a Form/List titled "Settings" with exactly four NavigationLinks — Device, Sync, Connection, About. It keeps its three @ObservedObject properties (dashboardViewModel, liveViewModel, scanViewModel) and passes them into the sub-page destination closures, so the ContentView → SettingsView call site signature is unchanged.
2. DeviceSettingsView.swift owns: device name, UUID, connection state (connectionStatus helper), battery row (batteryText/batterySymbol), a Disconnect button (dashboardViewModel.disconnect()), and the Change Device button which disconnects then presents ScanView via a @State Bool + .navigationDestination (moved verbatim from today's SettingsView). Owns the statusRow helper.
3. SyncSettingsView.swift owns: Sync and Disconnect buttons (with the existing disabled logic), the pipeline stepper (pipelineStepper, stepState(for:), currentStepIndex, private StepState enum and PipelineStepView nested type all move here), progress bar + percent, pipeline status row (pipelineStatusText), discovered files list, the Last Sync row (lastSyncText/formatDate), and the whole Live Metrics section (Open Live Metrics NavigationLink → LiveView(viewModel: liveViewModel), Start/Stop buttons). Owns the statusRow usage for last-sync/status rows.
4. ConnectionSettingsView.swift owns the two toggles, keeping the exact @AppStorage keys "autoConnect" and "syncOnConnect" so persisted preferences survive the move. No view models needed.
5. AboutSettingsView.swift owns the Version row (appVersion helper). No view models needed.
6. Hoist the "Connection Error" alert from SettingsView to the NavigationStack level in ContentView.swift (dashboardViewModel is already available there). Rationale: an .alert attached to SettingsView may not present while a sub-page is pushed on top of it, so sync/connection errors could silently fail to surface. errorBinding computed property is deleted with it.
7. Navigation: rely on the existing NavigationStack in ContentView.swift — do NOT add a new NavigationStack inside the Settings tab. Pushed sub-pages cover the tab bar, which matches the current behavior of the Live Metrics and Scan presentations already in SettingsView.
8. Small private helpers used by only one page (connectionStatus, batteryText/batterySymbol, pipelineStatusText, lastSyncText/formatDate, appVersion) move into that page's file. statusRow is needed by both Device and Sync pages; keep a private copy in each (8 lines) rather than adding a shared helper file.
9. New files are picked up automatically: App/project.yml sources cover the whole GarminSyncIos directory; after adding files regenerate with `cd App && xcodegen` (generated .xcodeproj is not committed) and build with `make build`.

## Acceptance criteria
- AC1 (SettingsView.swift): the Settings tab shows exactly four NavigationLinks (Device, Sync, Connection, About) and none of the original Device/Status/Sync/Live Metrics/Connection/Change Device/About section content remains in SettingsView.swift; if any original section content is still present, the criterion is unmet.
- AC2 (DeviceSettingsView.swift): device name, UUID, connection state, and battery rows render, and both Disconnect and Change Device → ScanView work; if the battery row is missing or Change Device does not present ScanView, unmet.
- AC3 (SyncSettingsView.swift): Sync/Disconnect buttons, pipeline stepper, progress, pipeline status, discovered files, last sync timestamp, and Live Metrics start/stop/open controls all render; if any of these is absent, unmet.
- AC4 (ConnectionSettingsView.swift): both toggles are bound to @AppStorage keys "autoConnect" and "syncOnConnect"; if a key changes or a toggle is missing, previously stored preferences are lost — unmet.
- AC5 (AboutSettingsView.swift): the version/build row renders; if missing, unmet.
- AC6 (ContentView.swift): the connection-error alert presents regardless of which tab or settings sub-page is visible; if the alert remains attached only to a covered SettingsView, errors may not surface — unmet.
- AC7 (whole Settings directory): `swiftformat --lint .` and `swiftlint` pass and no single type in the Settings directory exceeds a reasonable body length; if lint fails or SettingsView.swift remains an oversized type, unmet.

## Tests
No existing Settings view tests and no SwiftUI view-test infrastructure in the repo (App/GarminSyncIosTests covers view models and domain only). Behavior is unchanged, only reorganized, so no test changes are required. Validation for the build stage: `cd App && xcodegen && make build`, plus `swiftformat --lint .` and `swiftlint` per AGENTS.md.
