# Plan

Import FIT files from iOS device storage into GarminSync (task `fit-file-import-1798018754`).

## Confirmed user decisions (from interview)

- **D1 — Entry point (refined)**: a row in the **Settings screen** ("Import FIT file") that **navigates to a dedicated import screen** (`FitImportScreen`), following the codebase's Screen + ViewModel architecture pattern. The import screen hosts the `.fileImporter` modifier and the import flow UI; Settings itself does not present the file importer. Not the dashboard toolbar, not a new tab.
- **D2 — Type detection (hybrid)**: auto-detect the FIT file type from the file content's `file_id` message `type` field first; if detection fails, show a user-friendly manual type picker (Workout/Activity, Sleep, Heart rate variability, etc.). **Never** try all parsers blindly.
- **D3 — Device association (revised)**: link imported rows to the **registered/connected device** so they appear in the dashboard and detail screens (those queries filter by deviceId). If **no device is registered or connected**, the app **asks the user which device the FIT file came from** via a device picker; the user's selection is linked to the imported rows. **Standalone storage (device = nil) is used only when the user explicitly chooses "No device"** in that picker — it is never an automatic fallback.

## Requirements covered

- **R1**: User picks a FIT file from device storage via a document picker — SwiftUI's built-in `.fileImporter` modifier, which presents a `UIDocumentPickerViewController` under the hood.
- **R2**: FIT file type is determined from file content (`file_id` message `type` field) or user selection.
- **R3**: Parsed FIT data is persisted via the existing `SyncPersistenceService`.
- **R4**: Import entry point in app UI (Settings screen row navigating to a dedicated import screen, per D1).
- **R5**: Error handling for invalid/unsupported FIT files.

## Owning paths

Declared here, inside the `# Plan` section, so it covers every criterion below:

- `Sources/GarminCore/FitFileTypeDetector.swift` (new) — content-based FIT file-type detection.
- `Sources/GarminCore/FitParserRegistry.swift` (existing, unchanged) — type → typed parser mapping; the import flow only ever calls it with one resolved `GarminFileType`.
- `App/GarminSyncIos/Data/FitFileImportService.swift` (new) — import orchestration: read picked file, size-check, detect type, parse, resolve device, persist, and (toggle-gated) best-effort HealthKit export via the existing HealthKitExport module.
- `App/GarminSyncIos/Data/SyncPersistenceService.swift` (modified) — gains a standalone persist path (device = nil, reachable only via the explicit "No device" choice) and a `knownDevices()` fetch returning Sendable DTOs for the device picker, alongside the existing device-bound `persist`.
- `App/GarminSyncIos/Presentation/Screens/Settings/SettingsScreen.swift` (modified) — hosts the "Import FIT file" row, a `NavigationLink` to `FitImportScreen`.
- `App/GarminSyncIos/Presentation/Screens/Import/FitImportScreen.swift` (new) — dedicated import screen (Screen + ViewModel pattern) hosting the `.fileImporter` modifier, the import flow UI (instructions, status, result alerts, type picker and device picker sheets), and the persisted HealthKit export toggle (`@AppStorage`).
- `App/GarminSyncIos/Presentation/Screens/Import/FitImportViewModel.swift` (new) — view model of `FitImportScreen`: import flow state machine and user-facing outcomes.
- `App/GarminSyncIos/Presentation/Screens/Import/FitImportTypePicker.swift` (new) — manual type picker sheet shown when auto-detection fails.
- `App/GarminSyncIos/Presentation/Screens/Import/FitImportDevicePicker.swift` (new) — device picker sheet shown when no device is registered/connected at import time (D3 revised).
- `App/GarminSyncIos/Presentation/ContentView.swift` and `App/GarminSyncIos/GarminSyncIosApp.swift` (modified) — wiring of the new view model and services.
- `Tests/GarminCoreTests/FitFileTypeDetectorTests.swift` (new) and app-side tests under `App/GarminSyncIosTests/` (new).

## Architecture and data flow

### 1. Entry point (R4, D1)

`SettingsScreen` gains an "Import FIT file" row that is a `NavigationLink` to the dedicated `FitImportScreen`, following the codebase's Screen + ViewModel architecture pattern (the row uses the existing `settingsLink` visual style, since it now navigates rather than triggering an action). Tapping it pushes `FitImportScreen`, which hosts the import flow UI and the `.fileImporter` modifier. On `FitImportScreen`, a "Choose FIT file…" button sets `fitImportViewModel.isImportFilePickerPresented = true`, presenting the `.fileImporter` modifier attached to the import screen — Settings itself never presents the file importer.

### 2. Document picking (R1)

File picking uses SwiftUI's built-in **`.fileImporter` modifier** attached to `FitImportScreen` (the dedicated import screen) — no custom `UIViewControllerRepresentable` wrapper. (`.fileImporter` presents a `UIDocumentPickerViewController` under the hood, so R1 is satisfied by the framework component.) The modifier and its closures live in `FitImportScreen`'s body, bound to `FitImportViewModel`:

```swift
.fileImporter(
    isPresented: $fitImportViewModel.isImportFilePickerPresented,
    allowedContentTypes: [UTType(filenameExtension: "fit")],
    allowsMultipleSelection: false
) { result in
    fitImportViewModel.filePickerDidFinish(with: result)
} onCancellation: {
    fitImportViewModel.filePickerDidCancel()
}
```

- `allowedContentTypes` uses `UTType(filenameExtension: "fit")` — a dynamic UTType created from the extension, so the picker is restricted to `.fit` files **without** requiring Info.plist changes.
- `allowsMultipleSelection = false`.
- `onCompletion` receives `Result<URL, Error>`: `.success(url)` starts the import flow with the picked file URL; `.failure(error)` surfaces an error alert (R5).
- `onCancellation` returns the view model to `idle` with **no** import.

The picked URL is security-scoped: the import service calls `startAccessingSecurityScopedResource()` before reading and `stopAccessingSecurityScopedResource()` on **every** exit path (success and all error paths) — see AC10.

### 3. Type detection (R2, D2)

New `FitFileTypeDetector` in `GarminCore` (public enum, beside `FitParserRegistry`):

```swift
public enum FitFileTypeDetector {
    /// Reads the FIT `file_id` message from `data` and maps its `type`
    /// field to a `GarminFileType`. Returns nil when the data is not a
    /// readable FIT file, has no `file_id` message, or the type value is
    /// not a known FIT file type.
    public static func detect(_ data: [UInt8]) -> GarminFileType?
}
```

Implementation: reuse the FIT Swift SDK exactly the way the typed parsers do — `Decoder(stream:)` + `MesgBroadcaster` with a `FileIdMesg` listener, then `decoder.read()`. The `file_id` `type` field's raw value matches the FIT profile file-type numbering that `GarminFileType.subType` already encodes, so mapping is `GarminFileType.from(dataType: 128, subType: rawValue)` (128 = FIT-file `dataType` per `GarminFileType.dataType`). No new dependency: FITSwiftSDK is already a `GarminCore` dependency (`Package.swift`).

Detection result handling in `FitFileImportService`:

- `detect` returns a type **with a typed parser** (per `FitParserRegistry`: activity, monitor/monitorA/monitorDaily/metrics/device58/summary/totals, sleep/slpDisr, hrvStatus, weight/bloodPressure) → import directly with that type.
- `detect` returns a type **without a typed parser** (e.g. `.settings`, `.workouts`) → unsupported-type error (R5), no import.
- `detect` returns **nil** → transition to manual type selection (D2): present `FitImportTypePicker`, a sheet listing only the importable types with friendly labels — "Workout / Activity", "Monitoring / Daily activity", "Sleep", "Heart rate variability", "Weight & blood pressure". The user picks one, and the import runs with that `GarminFileType`. Cancelling the sheet performs **no** import and returns to idle. Blind try-all-parsers is explicitly out of scope (D2).

### 4. Parsing, device resolution, and persistence (R3, D3 revised)

`FitFileImportService.import(data:fileType:)` runs in this order so that size and parse errors surface before any device prompt:

1. **File size check (100 MB limit, user-confirmed)**: before any parsing, verify the picked file's size — from the URL's resource values (`.fileSize`) or the read data's byte count — against the 100 MB limit (104,857,600 bytes). If the file exceeds the limit, return a "file too large" error: the view model shows a user-facing error alert (R5) and **nothing is parsed or persisted** (AC12).
2. `FitParserRegistry.parse(data, fileType:)` → `FitParseResult?`.
   - `nil` → unsupported-type error (the detector may have resolved a type the registry cannot parse).
   - throws → parse error (R5).
3. Resolve the target device (D3, revised):
   - If a device is registered/connected (`DeviceRegistrationStore.isDeviceRegistered` with `lastConnectedDeviceId`, or `BLEGarminRepository.currentConnectedDevice`), persist with that device: `SyncPersistenceService.persist(result, deviceId: device.id.uuidString, deviceName: device.name)` — the same identity the BLE sync path uses (`GarminFileSyncService` line ~765), so imported rows join the existing per-device dedup sets and appear in device-filtered dashboard/detail queries.
   - If **no device is registered or connected**, present `FitImportDevicePicker` (view model state `awaitingDeviceSelection`): it lists the `Device` rows already stored in SwiftData — fetched through a new `SyncPersistenceService.knownDevices() async -> [DeviceInfo]` that returns Sendable DTOs (`deviceId`, `name`) so no `PersistentModel` object leaves the actor — plus a **"No device"** option. The user selects the source device; imported rows are linked to that device using its stored `deviceId`/`deviceName` (same identity domain as BLE-synced rows, so dedup and dashboard queries match). Choosing **"No device"** explicitly persists standalone via `SyncPersistenceService.persistStandalone(_:)` (rows with `device = nil`). Cancelling the picker performs **no** import and returns to idle.
4. **HealthKit export (toggle-gated, A1 revised)**: after a successful persist, if the `exportImportedFitToHealthKit` setting is enabled, `FitFileImportService` performs a **best-effort** HealthKit export reusing the existing HealthKitExport module — the same `HealthKitRepository` (`HealthKitExportService`) already constructed and wired in `GarminSyncIosApp.init` — with the same per-type export mapping as `GarminFileSyncService.exportToHealthKit` (monitoring → activity samples, sleep → sleep session, HRV → samples, vitals → weight samples). If HealthKit authorization has not been requested yet, request it through the existing `RequestHealthKitAuthorizationUseCase` pattern first. Export failure is **log-only** (mirroring the BLE path's best-effort semantics): the import is still reported as succeeded because persistence already succeeded. When the toggle is disabled, no HealthKit call is made.
5. `SyncPersistenceService` change: generalize the private `persistActivity/persistMonitoring/persistSleep/persistHrv/persistVitals` helpers and `fetchForDevice`/`existingKeys` to accept `Device?`. With `device == nil`, dedup keys are collected over rows whose device is nil (standalone dedup domain, reachable only via the explicit "No device" choice). The existing public `persist(_:deviceId:deviceName:)` keeps its signature and behavior — it resolves/creates the `Device` and forwards to the same private path. No SwiftData schema change: all models already have optional `device` relationships, so **no migration is required**.

The import runs as an async operation off the Main actor (the service is not Main-actor-isolated; only the view model touches UI state). A single `modelContext.save()` per import keeps persistence atomic — a failed save leaves no partial rows (AC9).

### 5. HealthKit export toggle (A1 revised)

Placement decision (architect, based on codebase patterns): the toggle is a **persisted app setting** surfaced as a `Toggle` on `FitImportScreen`, using `@AppStorage("exportImportedFitToHealthKit")` — the same pattern `ConnectionSettingsScreen` uses for its `autoConnect`/`syncOnConnect` toggles, so the choice survives relaunches with no new storage code. Default: **on** — imported data then behaves like BLE-synced data, which the app always exports to HealthKit; users who do not want this can switch it off (if the product prefers opt-in, flip the default — a one-word change). `FitImportViewModel` exposes the binding and passes the value as a parameter to `FitFileImportService.import`, so the Data layer never touches `UserDefaults` directly.

### 6. View model state machine

`FitImportViewModel`, the view model of `FitImportScreen` (Main actor), states: `idle` → `pickingFile` → `detecting` → (`awaitingTypeSelection` if detection failed) → `parsing` → (`awaitingDeviceSelection` if no device is registered/connected) → `importing` → `succeeded` | `failed(FitImportError)`. The view model exposes `isImportFilePickerPresented: Bool` as the binding for the `.fileImporter` modifier; `filePickerDidFinish(with:)` handles the `Result<URL, Error>` from `onCompletion` (`.success` → `detecting`, `.failure` → `failed`), and `filePickerDidCancel()` handles `onCancellation`. Cancelling the file importer or either picker returns to `idle` with no import. User-facing outcomes are presented as alerts/sheets from the view: success confirmation, and error alerts per R5. After a successful import, trigger a dashboard data reload using the existing pattern (`DebugSettingsScreenViewModel` already demonstrates a `reloadStats` closure wired in `GarminSyncIosApp.init`) so newly imported rows appear without restarting the app.

### 7. Error handling (R5)

| Scenario | Outcome |
|---|---|
| Picked file is not a readable FIT file (bad header, decoder throws during detection) | "Not a valid FIT file" alert; nothing persisted |
| Picked file exceeds the 100 MB size limit | "File too large" alert; nothing parsed or persisted |
| FIT file with undetectable type, user cancels type picker | Silent return to idle; nothing persisted |
| No device registered/connected, user cancels device picker | Silent return to idle; nothing persisted |
| Resolved type has no typed parser (registry returns nil) | "This file type isn't supported for import" alert listing supported kinds; nothing persisted |
| Typed parser throws | "Could not parse this file" alert; nothing persisted |
| Security-scoped resource access fails | Error alert; import aborted |
| SwiftData save fails | Error alert; no partial rows (single atomic save) |
| HealthKit export fails (toggle enabled) | Log only; import still reported as succeeded (persistence already succeeded) |

## Assumptions (flagged, not user-confirmed)

- **A1 — HealthKit export toggle (user-confirmed, replacing the previous assumption)**: imported data can optionally be exported to HealthKit after persistence. A persisted toggle (`@AppStorage("exportImportedFitToHealthKit")`, default **on** for consistency with the BLE sync path, which always exports) controls this: when enabled, imported data is exported to HealthKit after persistence via the existing HealthKitExport module; when disabled, imported data is persisted to SwiftData only. Placement: a `Toggle` on `FitImportScreen`, following the codebase's `@AppStorage` + `Toggle` pattern in `ConnectionSettingsScreen`. See data flow sections 4 and 5 and AC13.
- **A2 — Device picker contents**: when no device is registered/connected, the picker lists only the `Device` rows already stored in SwiftData (from previous syncs) plus "No device". If the store is empty and nothing is connected, "No device" is the only choice — manual entry of a new device name is **not** planned; if the user needs that, it is a follow-up question.
- **A3 — Standalone visibility**: rows persisted with `device = nil` (only via the explicit "No device" choice in the device picker) will **not** appear in device-filtered dashboard/detail queries. Accepted consequence of D3; surfacing standalone data in the UI is out of scope.
- **A4 — File size limit (user-confirmed)**: imports enforce a **100 MB maximum file size** (104,857,600 bytes). The check runs in `FitFileImportService` after the file is picked and before any parsing or persistence — an oversized file produces a user-facing "file too large" error alert and persists nothing (AC12).

## Security and privacy

- The file never leaves the device: picking happens through the user-consented document picker; no network transfer is involved.
- Security-scoped resource access is balanced on every path (`start`/`stopAccessingSecurityScopedResource`, AC10).
- FIT activity files may contain precise GPS coordinates; they are stored in the same local SwiftData store as BLE-synced data, under the same privacy model. The only data export is to **Apple Health**, and only when the user-enabled HealthKit toggle is on (A1 revised); otherwise no data leaves the device.
- No secrets, credentials, or configuration values are involved; no new dependencies are added (FITSwiftSDK is already used).

## Accessibility

- The Settings row and type-picker sheet use standard SwiftUI `Button`/`List`/`Picker` controls with localized labels (`String(localized:)`, matching the codebase's `SWIFT_EMIT_LOC_STRINGS` setting), so VoiceOver and Dynamic Type work through the standard frameworks. No custom gesture or drag-only interaction is introduced.

## Migrations and rollback

- **No SwiftData schema change** (standalone persist uses existing optional `device` relationships) → no migration plan needed; existing `PersistenceMigrationPlan` is untouched.
- **Rollback**: the feature is additive. Removing it means deleting the new files and reverting the three modified app files; persisted rows from earlier imports remain valid SwiftData rows (they are ordinary model instances). Re-importing the same file is idempotent due to per-device date/timestamp dedup keys (AC6).

## Compatibility

- Deployment target iOS 18.0: SwiftUI's `.fileImporter` modifier (iOS 14+), `UTType(filenameExtension:)`, and SwiftData are all available. The `#if canImport(SwiftData)` pattern used across the app is respected: on a platform without SwiftData the import row shows a "not available" state instead of crashing (mirroring the `NullHealthStatsRepository` fallback pattern).
- New source files under `App/GarminSyncIos/` are picked up by the XcodeGen glob in `App/project.yml`; regenerate with `make configure` / `cd App && xcodegen` (the generated `.xcodeproj` is not committed).

## Tests

- `Tests/GarminCoreTests/FitFileTypeDetectorTests.swift` (Swift Testing, matching existing `FitParserRegistryTests` style): detect the correct `GarminFileType` for the existing golden fixtures under `Tests/GarminCoreTests/Fixtures/` (activity, monitoring, sleep, hrv directories); return nil for non-FIT bytes and for FIT data without a readable `file_id` type.
- App-side tests under `App/GarminSyncIosTests/` (existing `Data/` and `Presentation/` test layout): `FitFileImportService` tests with a mock persistence repository covering (a) registered-device persist uses the registered device id, (b) no registered device → device picker is presented and the selected device is used for persist, (c) explicit "No device" choice → standalone persist with nil device, (d) picker cancellation → no import, (e) unsupported type → error, nothing persisted, (f) parser throw → error, nothing persisted, (g) file larger than 100 MB → "file too large" error, nothing parsed or persisted, (h) HealthKit export runs via a mock `HealthKitRepository` when the toggle is enabled and is skipped when disabled, with export failure logged but the import still reported as succeeded; `FitImportViewModel` tests covering the `fileImporter` completion/cancellation closures (`filePickerDidFinish` with `.success` and `.failure`, `filePickerDidCancel`), the detection-failure → manual-type-picker transition, and the no-device → device-picker transition; `SyncPersistenceService` tests covering `knownDevices()` DTO mapping and standalone-persist dedup on re-import, using the existing in-memory `ModelConfiguration` test pattern. (The framework `.fileImporter` modifier itself needs no unit test — its presentation is verified in the manual validation step.)

## Documentation

- Update `docs/architecture/fit-parsing.md` with a short concept-level note that FIT files can also be imported from device storage through a dedicated import screen reached from the Settings screen, and that the file type is read from the `file_id` message with a manual fallback. Per repo rules, describe the concept only — no file inventories, symbol names, or wiring details in `docs/`.

## Validation and rollout

- Build and test via the Xcode MCP tools per `AGENTS.md` (`mcp_xcode.BuildProject`, `mcp_xcode.RunAllTests`); run `swiftformat --lint .` and `swiftlint` before commit per `AGENTS.md`.
- Manual validation on a simulator or device: open Settings → "Import FIT file" (navigates to the import screen) → "Choose FIT file…" → pick a fixture `.fit` file from Files → imports and appears on the dashboard; pick a non-FIT file → error alert; pick a FIT file with unknown type → manual type picker appears; pick a file larger than 100 MB → "file too large" alert, nothing imported.
- Rollout: additive feature behind the Settings row; no feature flag, no staged rollout needed.

## Acceptance criteria

Each criterion names its owning path and the observable failure that proves it unmet.

- **AC1 (R4, D1)** — Owner: `App/GarminSyncIos/Presentation/Screens/Settings/SettingsScreen.swift` + `App/GarminSyncIos/Presentation/Screens/Import/FitImportScreen.swift`. The Settings screen contains an "Import FIT file" row that is a `NavigationLink` to the dedicated `FitImportScreen`, which hosts the `.fileImporter` document picker restricted to `.fit` files. *Unmet when*: the row is absent, does not navigate to the import screen, the import screen presents no picker, or the picker offers non-`.fit` files.
- **AC2 (R1)** — Owner: `App/GarminSyncIos/Presentation/Screens/Import/FitImportScreen.swift` + `FitImportViewModel.swift`. File picking uses SwiftUI's built-in `.fileImporter` modifier attached to `FitImportScreen`, with `allowedContentTypes: [UTType(filenameExtension: "fit")]` and `allowsMultipleSelection: false`; picking a file delivers its URL to the import flow via `onCompletion`, and `onCancellation`/dismissal performs no import. *Unmet when*: selection never reaches the import flow via `onCompletion`, or cancellation still triggers an import.
- **AC3 (R2, D2)** — Owner: `Sources/GarminCore/FitFileTypeDetector.swift`. `FitFileTypeDetector.detect` returns the correct `GarminFileType` for FIT files whose `file_id` message declares a known type (verified against the `Tests/GarminCoreTests/Fixtures/` golden files), and returns nil for non-FIT data or FIT data without a readable `file_id` type. *Unmet when*: a golden fixture is detected as the wrong type, or garbage input is detected as a valid type.
- **AC4 (R2, D2)** — Owner: `App/GarminSyncIos/Presentation/Screens/Import/FitImportTypePicker.swift` + `FitImportViewModel.swift`. When detection returns nil, the user is shown a manual picker listing only the importable types (those with a typed parser in `FitParserRegistry`); choosing one imports with exactly that type; cancelling performs no import. Blind try-all-parsers never occurs. *Unmet when*: no picker appears on detection failure, the picker offers a type with no typed parser, or any code path parses the file with more than one parser.
- **AC5 (R3, D3 revised)** — Owner: `App/GarminSyncIos/Data/FitFileImportService.swift` + `App/GarminSyncIos/Data/SyncPersistenceService.swift`. Parsed results are persisted through `SyncPersistenceService` linked to a device: with a registered/connected device, rows carry that device and appear in device-filtered dashboard queries; with no device registered/connected, the device picker is shown and the user's selected device is linked to the imported rows; rows persist with `device = nil` **only** when the user explicitly chooses "No device". *Unmet when*: a registered-device import stores rows with a nil or different device, the picker is not shown when no device exists, a selection links rows to the wrong device, or standalone rows appear without an explicit "No device" choice.
- **AC6 (R3)** — Owner: `App/GarminSyncIos/Data/SyncPersistenceService.swift`. Re-importing the same file does not create duplicate rows (dedup via the existing per-device date/timestamp keys, extended to the standalone nil-device domain, which is only reachable via the explicit "No device" choice). *Unmet when*: a second import of the same file produces duplicate `Workout`/`ActivityRecord`/`SleepSession` rows.
- **AC7 (R5)** — Owner: `App/GarminSyncIos/Data/FitFileImportService.swift`. A picked file that is not a valid FIT file produces a user-facing "not a valid FIT file" error and persists nothing. *Unmet when*: no error is shown, or any row is persisted from invalid input.
- **AC8 (R5)** — Owner: `App/GarminSyncIos/Data/FitFileImportService.swift`. A FIT file whose resolved type has no typed parser (e.g. `.settings`) produces an "unsupported file type" error listing the supported kinds and persists nothing. *Unmet when*: the import silently succeeds, crashes, or persists data for an unsupported type.
- **AC9 (R5)** — Owner: `App/GarminSyncIos/Data/SyncPersistenceService.swift`. A parse failure or a SwiftData save failure produces an error alert and leaves no partial rows behind (single atomic `modelContext.save()` per import). *Unmet when*: an error occurs without an alert, or partially imported rows are visible afterwards.
- **AC10 (R1, security)** — Owner: `App/GarminSyncIos/Data/FitFileImportService.swift`. The security-scoped resource of the picked file is released (`stopAccessingSecurityScopedResource`) on every exit path — success and every error path. *Unmet when*: any import path returns without balancing `startAccessingSecurityScopedResource`, leaking document access.
- **AC11 (R3, D3 revised)** — Owner: `App/GarminSyncIos/Presentation/Screens/Import/FitImportDevicePicker.swift` + `SyncPersistenceService.knownDevices()`. When no device is registered/connected at import time, the device picker lists every `Device` row stored in SwiftData plus a "No device" option, and cancelling it performs no import. *Unmet when*: the picker omits a stored device, lacks the "No device" option, or cancellation still triggers an import.
- **AC12 (R5)** — Owner: `App/GarminSyncIos/Data/FitFileImportService.swift`. A picked file larger than 100 MB (104,857,600 bytes) is rejected with a user-facing "file too large" error alert before any parsing or persistence occurs. *Unmet when*: an oversized file is parsed, persisted, or imported without an error alert.
- **AC13 (R3, A1 revised)** — Owner: `App/GarminSyncIos/Presentation/Screens/Import/FitImportScreen.swift` + `App/GarminSyncIos/Data/FitFileImportService.swift`. A persisted toggle (`@AppStorage("exportImportedFitToHealthKit")`, default on) on `FitImportScreen` controls HealthKit export of imported data: when enabled, the HealthKitExport module is invoked best-effort after a successful persist; when disabled, only SwiftData persistence occurs and no HealthKit call is made; the toggle value persists across app launches. *Unmet when*: HealthKit export runs while the toggle is disabled, the toggle state is not persisted across launches, or a HealthKit export failure fails the import.
