# Sync branch review fix roadmap

## Source and scope

Review of `route/sync-stop-on-error` against `origin/main` at `42ea214721ae7b0bc56d85bc8958d9e6b3939ef5`, including uncommitted and untracked files. This roadmap records the review findings; it does not implement the fixes.

Spec sources:

- `docs/roadmaps/sync-parity-gadgetbridge-plan.md`
- `docs/roadmaps/sync-stop-button-plan.md`
- `docs/architecture/phases.md`
- The newer user requirements for the two-phase sync flow and file-backed debug logging. These newer requirements override conflicting older roadmap lines.

## Remediation order

1. **P0 — correctness and commit blockers:** S1, P1, P2, P13, P14.
2. **P1 — specification decisions and parity:** P3–P8 and P15. Where the older spec conflicts with the newer two-phase requirement, record an explicit decision instead of silently changing behavior.
3. **P2 — scope review and maintainability cleanup:** S2–S14 and P9–P12.

## Standards findings

### Hard violation

- [ ] **S1 — P0: Fix the SwiftFormat gate in `Sources/GarminCore/DebugLogging.swift`.** The `guard` at lines 107–108 violates `elseOnSameLine`; line 135 contains redundant `self`, violating `redundantSelf` and the AGENTS.md rule against redundant `self`. AGENTS.md requires SwiftFormat and SwiftLint to be clean before committing. The Standards review reported SwiftLint clean across 192 files and SwiftFormat clean on the other files.

### Baseline smells — judgement calls

- [ ] **S2 — P2: Deduplicate hex byte encoding.** The same `bytes.map { String(format: "%02x", $0) }.joined()` shape appears in `App/GarminSyncIos/Data/GarminFileSyncService.swift:511`, `Sources/GarminProtobuf/ProtobufMessageHandler.swift:311`, `Sources/BLEKit/GarminPeripheralTransport.swift:92`, `Sources/GarminCore/MlrCommunicator.swift:173,277`, `Sources/GarminCore/FileV2TransferHandler.swift:100,193`, and `Sources/GarminCore/CommunicatorV2.swift:74`. Extract one shared helper.
- [ ] **S3 — P2: Deduplicate transfer failure construction.** `Sources/GarminCore/FileV2TransferHandler.swift:101,138,148,156,161,175` repeats the same failed `FileV2DownloadedData` construction. Introduce one failure helper.
- [ ] **S4 — P2: Deduplicate protobuf acknowledgement builders.** `Sources/GarminProtobuf/ProtobufMessageHandler.swift:317,330` contains near-identical `setKeptAck` and `setDiscardedAck` implementations. Parameterize the status.
- [ ] **S5 — P2: Reduce repeated latch guards.** `App/GarminSyncIos/Domain/UseCases/SyncPipeline.swift:80,109,126,140,150,169,190` repeats the same `latchedFailure` guard with different log messages. Hoist or centralize the check where practical.
- [ ] **S6 — P2: Deduplicate Smart/fileAccess sending.** `App/GarminSyncIos/Data/GarminFileSyncService.swift:130,747,1090,1152` repeats the Smart wrapper and `sendSmart` shape. Introduce a shared send helper.
- [ ] **S7 — P0/P2: Remove the repeated disabled condition.** `App/GarminSyncIos/Presentation/Features/Settings/SyncSettingsView.swift:22–24,30–32,37–39` repeats the connection/busy condition. Fix the Stop-button behavior in P13 while simplifying the conditions.
- [ ] **S8 — P2: Review dead legacy sync-start code.** `Sources/GarminCore/FilterMessage.swift`, `Sources/GarminCore/SupportedFileTypesMessage.swift`, related status parsing, and `Tests/GarminCoreTests/LegacySyncStartMessageTests.swift` have no production construction path because the legacy sequence was removed. Remove them or restore a justified production path through the P3 decision.
- [ ] **S9 — P2: Remove or use `Fragment.num`.** `Sources/GarminCore/MlrCommunicator.swift:365` declares the field and lines 135, 140, and 293 assign it, but no code reads it.
- [ ] **S10 — P2: Remove or use the dead localization entry.** `App/GarminSyncIos/Resources/Localizable.xcstrings` adds `Could not sync %d file(s): %@`, but no Swift code references that key.
- [ ] **S11 — P2: Fix misplaced documentation comments.** `Sources/GarminCore/FileTransferHandler.swift:113–136` places the `handle(_:)` documentation next to the `suppressNextAck` documentation so both attach to the property and `handle(_:)` is undocumented.
- [ ] **S12 — P2: Deduplicate the pipeline test helper.** `App/GarminSyncIosTests/Domain/SyncPipelineTests.swift:253,270` duplicates `makePipelineWithRepository` and `makePipeline` construction.
- [ ] **S13 — P2: Bundle export-naming parameters.** `App/GarminSyncIos/Data/ExportFileNaming.swift:10` and `App/GarminSyncIos/Domain/Repositories/GarminFileExportRepository.swift:11` pass the same related fields separately. Consider a small export descriptor type.
- [ ] **S14 — P2: Reduce repeated closed guards.** `Sources/GarminCore/MlrCommunicator.swift:128,264,281,325` repeats the closed-state guard and warning shape. Consider one `ensureOpen()`-style helper while retaining method-specific messages where needed.

## Spec findings

### Missing or partial requirements

- [ ] **P1 — P0: Add the persisted debug-logging toggle.** `Sources/GarminCore/DebugLogging.swift:44–60` keeps `isEnabled` only in memory, defaults it to false, and has no app or Settings integration. No code sets it to true. Add a persisted UserDefaults/AppStorage setting, initialize the recorder at launch, and add the Settings control. Ensure `Sources/GarminCore/DebugLogging.swift` is tracked so the dependent logger call sites build from a clean checkout.
- [ ] **P2 — P0: Make enabled and disabled logging behavior reachable and consistent.** Disabled must produce no os.log/console output and no file output; enabled must write to both. The `SyncLogger` guards implement the disabled facade behavior, but the enabled path is currently unreachable because P1 is missing. If the requirement applies app-wide, route or remove the ungated `print` calls in `Sources/GarminCore/ZlibInflator.swift:90` and `App/GarminSyncIos/Data/BackgroundSyncManager.swift:47`.
- [x] **P3 — P1: Resolve the legacy-flush specification gap.** `App/GarminSyncIos/Data/GarminFileSyncService.swift:317–319` says the legacy sequence is not implemented. The parity plan’s B4/AC-13 requires a default-OFF toggle and legacy sequence when enabled; AC-5 and AC-6 therefore remain unmet. Implement the specified sequence or obtain an explicit spec deviation. **Deviation accepted:** the legacy GFDI sequence is intentionally not implemented. Some watch firmwares freeze on the legacy GFDI sync request (Gadgetbridge #6700), so the sync always starts with the direct V2 file list. The legacy sequence and its associated code (`FilterMessage`, `SupportedFileTypesMessage`) have been removed.
- [ ] **P4 — P1: Resolve the GFDI-ready initialization gap.** `App/GarminSyncIos/Data/GarminFileSyncService.swift:349–352` deliberately omits the supported-file-types, sync-ready, and battery burst required by M2/AC-2. Implement it or record an approved deviation.
- [x] **P5 — P1: Resolve zero-byte close parity.** `Sources/GarminCore/FileV2TransferHandler.swift:146` fails the item on a zero-byte close, while FLAG-1/AC-18 specifies no terminal result, an occupied slot, and a stalled queue. Implement the specified behavior or document the robust deviation explicitly. **Implemented:** zero-byte close now logs a warning and returns without producing a terminal result, matching Gadgetbridge behavior (GarminSupport.java onClose).
- [x] **P6 — P1: Resolve unexpected-first-message behavior.** `Sources/GarminCore/FileV2TransferHandler.swift:117` logs and ignores an unexpected first message, while T1/AC-15 requires the transfer to fail and the item to be cleared. Implement the criterion or record an approved deviation. **Implemented:** unexpected first message now logs an error and fails the item (terminate with failure), matching Gadgetbridge behavior (GarminSupport.java onMessage).
- [x] **P7 — P1: Reconcile B3/AC-14 with the newer two-phase flow.** The parity plan requires inline per-file processing in the transfer-completion callback and says a separate batch pass fails the criterion. The newer user requirement explicitly requires downloading all files before importing them. Update the stale roadmap line or obtain a documented exception; do not treat the two-phase implementation as an accidental violation. **Documented exception:** the two-phase implementation (download all files first, then import in a batch) follows the newer user requirement. The parity plan's B3/AC-14 (inline per-file processing) is stale and superseded by the newer requirement.
- [x] **P8 — P1: Reconcile stop semantics with the two-phase flow.** `docs/roadmaps/sync-stop-button-plan.md` says the in-flight item finishes and is marked synced, while the implementation leaves it unsynced under the newer download-all-first requirement. Decide the intended stop behavior and update code, tests, and the roadmap consistently. **Decision:** the current implementation's stop behavior is intended for the two-phase flow — when Stop is pressed, the session ends as `.idle`, downloaded files are not marked synced, and they are pulled again on the next sync. The old stop-button plan (in-flight item finishes and is marked synced) was designed for the single-phase flow and is stale.

### Scope creep

- [ ] **P9 — P2: Review the MLR addition.** `Sources/GarminCore/MlrCommunicator.swift`, `Sources/GarminCore/MlrServiceWriter.swift`, their wiring, and the new MLR tests are substantial functionality not requested by the reviewed specs. Keep, justify, or split this work explicitly.
- [ ] **P10 — P2: Review unrelated UI refactors.** The insights detail views and `App/GarminSyncIos/Presentation/Features/Live/LiveMetricRow.swift` changed alongside the sync work, apparently as rebase-fallout repair. Confirm that each change is required and separately justified.
- [ ] **P11 — P2: Review the Mark All as Not Synced action.** `ResetSyncedFlagsUseCase` and the button in `App/GarminSyncIos/Presentation/Features/Settings/SyncSettingsView.swift:33–38` were added without a corresponding spec request. Confirm scope or remove the extra UI action.
- [ ] **P12 — P2: Correct the README stop description.** `README.md` says the file currently downloading finishes and already-synced files are kept, but the implementation leaves the in-flight file unsynced under the two-phase flow. Make the documentation match the P8 decision.

### Implemented but looks wrong

- [ ] **P13 — P0: Fix the Stop button being disabled during a sync.** `App/GarminSyncIos/Presentation/Features/Settings/SyncSettingsView.swift:16–32` applies `.disabled(connectionState != .connected || isSyncBusy)` to the container holding both Sync and Stop. The container therefore disables Stop precisely while `isSyncBusy` is true, overriding the button’s own enabled condition and contradicting the stop-button acceptance criterion. Sync and Stop need independent disabled states; Stop must be enabled exactly while a sync is busy and must call `stopSync()`.
- [ ] **P14 — P0: Prevent premature completion.** `App/GarminSyncIos/Domain/UseCases/SyncPipeline.swift:157–159` can emit `.completed` when `processedFiles >= totalFiles` without waiting for the service’s drain confirmation. A late file-list page can then regress the UI to downloading. Completion must wait until all downloads and imports are finished, including late-page handling.
- [ ] **P15 — P1: Resolve the device-information reply deviation.** The implementation replies only once per connection, while AC-1 requires a reply whenever a device-information packet is received. The code comment says answering every packet makes the watch abort the file list. Implement the criterion or record an approved protocol deviation with a regression test.

## Validation checklist

- [ ] Run `swiftformat --lint .` and `swiftlint`; both must be clean before committing.
- [ ] Run the package tests and app tests using the repository’s Xcode MCP workflow; regenerate Sourcery mocks if protocols change.
- [ ] Verify the debug toggle persists across launch, disabled logging produces neither os.log/console nor file output, and enabled logging writes to both destinations.
- [ ] Verify `DebugLogging.swift` is included in version control and the app builds from a clean checkout.
- [ ] Add or update tests for Stop during an active sync, late file-list pages, two-phase completion, and the chosen stop semantics.
- [ ] Record explicit decisions and regression tests for P3–P6 and P15 rather than leaving silent spec deviations.

# Plan

## Verified current state (base commit d4b95f3)

The roadmap above was written at `4c72704`, before two commits landed on this branch. Verified against the current tree:

- **S1 is already fixed.** `Sources/GarminCore/DebugLogging.swift` was committed lint-clean in `fc68112` (after this roadmap). `swiftformat --lint .` reports 0/365 files requiring formatting and `swiftlint` reports 0 violations in 193 files at d4b95f3. No code change needed; the lint gates are the validation.
- **P1 is already implemented** in `6335bbc`: `DebugLogRecorder.enabledDefaultsKey = "debugLoggingEnabled"`, an `@AppStorage` toggle in `App/GarminSyncIos/Presentation/Features/Settings/DebugSettingsView.swift` (Settings → Debug section, `#if DEBUG`), launch restore in `App/GarminSyncIos/GarminSyncIosApp.swift` (`init`, `#if DEBUG`), recorder tests in `Tests/GarminCoreTests/DebugLogRecorderTests.swift`, a README "Debug logging" section, and `DebugLogging.swift` is git-tracked. No production code change needed; verification only (see D1).
- **P2's core is implemented.** Every `SyncLogger` method (`log`, `log(level:)`, `debug`, `error`, `warning`) guards on `DebugLogRecorder.shared.isEnabled` before both the os.log write and the file `record`, so disabled produces no os.log/console/file output from logger-routed call sites and enabled writes to both. The enabled path is now reachable through the P1 toggle. The two ungated `print` call sites are resolved by decision D2 (left unchanged).
- **P13 is still present.** `SyncSettingsView.swift` applies `.disabled(connectionState != .connected || isSyncBusy)` to the `HStack` container holding both the Sync and Stop buttons, which disables Stop exactly while `isSyncBusy` is true and overrides the button's own `.disabled(!isSyncBusy)`.
- **P14 is still present.** `SyncPipeline.swift` emits `.completed` from counters in two places: `.fileListReceived` (`processedFiles >= totalFiles`) and `.exportedToHealthKit` (`processedFiles >= totalFiles`), without waiting for the service's drain confirmation (`.allFilesProcessed`). A late file-list page can also regress the UI from `.completed` back to `.downloadingFiles`.

## Confirmed user decisions (this route)

- **D1 — debug-only toggle.** The persisted debug-logging toggle stays behind `#if DEBUG` in `DebugSettingsView.swift`, `GarminSyncIosApp.swift`, and the Settings → Debug section. Rationale: file-backed logs under Application Support are privacy-relevant debug-session artifacts; release builds keep debug logging disabled (already documented in README.md). P1 needs no code change.
- **D2 — ungated prints stay.** The `print` calls at `Sources/GarminCore/ZlibInflator.swift:90` (non-Compression fallback branch, dead on iOS) and `App/GarminSyncIos/Data/BackgroundSyncManager.swift:47` (background-sync schedule failure) are intentionally left unchanged and are NOT routed through `SyncLogger`. This is an explicit deviation from a strict app-wide reading of P2's "no console output while disabled": that guarantee applies to `SyncLogger`-routed output only. Recorded here so review does not re-flag it.
- **D3 — late pages after completion are ignored.** When a file-list page arrives after the session already emitted `.completed`, the pipeline latches session-over and ignores further `.fileListReceived`/progress/processing events for that session. Late files remain unsynced and are pulled on the next sync. No `GarminFileSyncService` change: any items a late page queues in the service are dropped by the next `requestFileList()` (which clears `pendingPullItems`).

## Owning paths

- `Sources/GarminCore/DebugLogging.swift` — S1 (lint), P1 (recorder), P2 (`SyncLogger` gate)
- `App/GarminSyncIos/Presentation/Features/Settings/DebugSettingsView.swift`, `App/GarminSyncIos/GarminSyncIosApp.swift` — P1 (toggle + launch restore, verify only per D1)
- `App/GarminSyncIos/Presentation/Features/Settings/SyncSettingsView.swift` — P13 (Stop button), S7 (condition dedupe)
- `App/GarminSyncIos/Domain/UseCases/SyncPipeline.swift` — P14 (completion + session-over latch)
- `App/GarminSyncIosTests/Domain/SyncPipelineTests.swift` — P14 test updates/additions
- `App/GarminSyncIosTests/Presentation/SyncSettingsViewTests.swift` (new) — P13 predicate tests
- `Tests/GarminCoreTests/DebugLogRecorderTests.swift` (or a new `SyncLoggerTests.swift` beside it) — P2 facade tests
- No changes to `App/GarminSyncIos/Data/GarminFileSyncService.swift` (D3), no protocol changes, no sourcery mock regeneration.

## S1 — SwiftFormat gate (verify only)

No code change. `Sources/GarminCore/DebugLogging.swift` is already lint-clean at the base commit. The builder runs `swiftformat --lint .` and `swiftlint` before committing (AGENTS.md requirement) and must keep both clean after the P13/P14 edits.

## P1 — persisted debug-logging toggle (implemented; verify only per D1)

No code change. Confirm by inspection and test run that: the `@AppStorage(DebugLogRecorder.enabledDefaultsKey)` toggle in `DebugSettingsView.swift` writes the same UserDefaults key that `GarminSyncIosApp.init` reads at launch; the toggle lives in the Settings → Debug section behind `#if DEBUG` (D1); `Tests/GarminCoreTests/DebugLogRecorderTests.swift` passes; `Sources/GarminCore/DebugLogging.swift` is tracked by git so a clean checkout builds the logger call sites.

## P2 — logging behavior consistency (core implemented; prints stay per D2)

No production code change (D2). Add facade-level tests so the P2 contract is verified through `SyncLogger`, not only through the recorder directly: with the shared recorder's `directoryOverride` pointed at a temporary directory (the existing `withTemporaryRecorder` pattern), assert that while `isEnabled == false` a `SyncLogger(category:).log/debug/error/warning` call creates no log file and appends nothing, and while `isEnabled == true` each call appends a line to `logFileURL`. The os.log copy is gated by the same `guard DebugLogRecorder.shared.isEnabled else { return }` that precedes `writeToOSLog` in every method — verified by inspection; os.log output cannot be asserted in a unit test.

## P13 — Stop button disabled state

File: `App/GarminSyncIos/Presentation/Features/Settings/SyncSettingsView.swift`.

1. Remove the container-level `.disabled(connectionState != .connected || isSyncBusy)` from the `HStack` that holds the Sync and Stop buttons. This is the line that disables Stop precisely while a sync is busy.
2. Sync button keeps its own disabled state: `.disabled(connectionState != .connected || isSyncBusy)` and calls `dashboardViewModel.sync()`.
3. Stop button: `.disabled(!dashboardViewModel.isSyncBusy)` — enabled exactly while a sync is busy (any stage other than `.idle`/`.completed`/`.failed`, per `DeviceViewModel.isSyncBusy`) — and calls `dashboardViewModel.stopSync()`, which forwards through `SyncPipelineUseCase.stopSync()` to `GarminFileSyncService.requestStopSync()` (all already implemented and tested in `DeviceViewModelTests`/`SyncPipelineTests`).
4. S7 dedupe: express the repeated `connectionState != .connected || isSyncBusy` condition once (e.g. a private computed property such as `syncControlsUnavailable`) and use it for the Sync and "Mark All as Not Synced" buttons, so the condition is not repeated inline.
5. Testability seam (matches the `ActivityRingsViewTests` pattern of testing extracted logic instead of rendering SwiftUI): extract the two disabled-state predicates as small pure internal functions (e.g. an internal `SyncControlAvailability` helper in `SyncSettingsView.swift` taking `GarminConnectionState`/`Bool` parameters) and unit-test them in a new `App/GarminSyncIosTests/Presentation/SyncSettingsViewTests.swift`: `stopDisabled` is false exactly when `isSyncBusy` is true; `syncDisabled` is true when disconnected or busy. No new dependencies, no protocol changes.

## P14 — premature completion

File: `App/GarminSyncIos/Domain/UseCases/SyncPipeline.swift`.

The service's authoritative completion signal is `.allFilesProcessed`, sent from `GarminFileSyncService.startImportPhase()` only after the import batch finishes AND `sessionHasOutstandingDownloads()` is false (late pages during the import phase re-open the download phase first). The drain check (`finishDownloadPhaseIfDrained`) runs at the end of every incoming GFDI packet (`handleGFIDPacket` step 5) and via `defer` in `processDownloadedFile`, so even an empty file list completes through drain → `startImportPhase` → `.allFilesProcessed`. The pipeline must therefore complete only on `.allFilesProcessed`.

Changes:

1. `handleSyncState(.fileListReceived)`: remove the counter-based `if processedFiles >= totalFiles { emitProgress(.completed …) }` emission entirely. Keep updating `totalFiles` and emit the `downloadingFiles` progress only when the count grew and the session is not over.
2. `handleFileProcessingEvent(.exportedToHealthKit)`: remove the counter-based `.completed` emission; always emit the `.exportingToHealthKit` progress (keep incrementing `processedFiles` for the stage/overall fractions).
3. Add `private var sessionCompleted = false`. Set it to `true` when `.completed` is emitted (only from the `.allFilesProcessed` handler after the fix); clear it in `resetSession()` (which already runs on `.idle` and `.requestingFileList`).
4. Session-over latch (D3): in `handleSyncState(.fileListReceived)`, `handleDownloadProgress`, and the `.downloaded`/`.persistedLocally`/`.exportedToHealthKit` cases of `handleFileProcessingEvent`, emit nothing once `sessionCompleted` is true (in addition to the existing `latchedFailure` guards). `.failed` already latches via `latchedFailure`.
5. `.allFilesProcessed` handler: keep emitting `.completed` and keep the duplicate-suppression guard (now backed by `sessionCompleted`).

Resulting state transitions: `.requestingFiles` → (file list pages update `totalFiles`, downloads emit `.downloadingFiles`) → drain → imports emit `.processingLocally`/`.exportingToHealthKit` → `.allFilesProcessed` → `.completed` (session over; late pages ignored) or → `.failed` (latched) or → `.idle` (stopped session). An empty file list (`.fileListReceived(0)`) emits no progress and completes at `.allFilesProcessed`.

Test updates in `App/GarminSyncIosTests/Domain/SyncPipelineTests.swift` — several existing tests assert the counter-based completion and must be rewritten to drive `.allFilesProcessed` instead:

- `twoPhaseFlowDownloadsAllBeforeImporting`, `midSyncUnchangedCountUpdateDoesNotResetProgress`, `paginationPageWithLargerCountStillCompletes`, `newFileDiscoveredMidSyncExtendsTotalAndCompletesAfterLastExport`: assert no `.completed` from exports alone, then send `.allFilesProcessed` and assert `.completed`.
- `emptyInitialListCompletesImmediately` → becomes "empty list completes at drain confirmation": `.fileListReceived(0)` emits nothing, `.allFilesProcessed` yields `.completed`.
- `newSessionAfterFailureCompletesNormally`, `stoppedSessionEndsIdleAndSubsequentSessionCompletes`: send `.allFilesProcessed` before asserting `.completed`.
- `drainAfterCompletedDoesNotDuplicateCompletion`: rewrite — `.fileListReceived(0)` emits nothing; first `.allFilesProcessed` completes; a repeated `.allFilesProcessed` is suppressed.
- New tests: `completionWaitsForDrainConfirmation` (counters reaching `totalFiles` never emit `.completed`); `latePageAfterCompletionIsIgnored` (D3: after `.completed`, a growing `.fileListReceived`, download progress, and processing events emit nothing and the stage stays `.completed`); `latePageDuringImportReopensDownloading` (a growing `.fileListReceived` during import emits `.downloadingFiles`, and `.completed` still waits for `.allFilesProcessed`).

## Acceptance criteria

- `Sources/GarminCore/DebugLogging.swift` — `swiftformat --lint .` and `swiftlint` both report zero violations; unmet if either reports any violation after the P13/P14 edits.
- `App/GarminSyncIos/GarminSyncIosApp.swift` and `App/GarminSyncIos/Presentation/Features/Settings/DebugSettingsView.swift` — the debug-logging toggle persists across launch and is restored at launch in debug builds; unmet if a debug relaunch leaves `DebugLogRecorder.shared.isEnabled` inconsistent with the stored UserDefaults value for `DebugLogRecorder.enabledDefaultsKey`.
- `Sources/GarminCore/DebugLogging.swift` — the file remains git-tracked; unmet if a clean checkout lacks it (logger call sites fail to build).
- `Sources/GarminCore/DebugLogging.swift` (`SyncLogger`) — while `isEnabled` is false, `SyncLogger` calls produce no file output; unmet if a log call while disabled creates or appends to `DebugLogRecorder.logFileURL`.
- `Sources/GarminCore/DebugLogging.swift` (`SyncLogger`) — while `isEnabled` is true, `SyncLogger` calls append a line to the log file behind the same guard that gates the os.log copy; unmet if an enabled call leaves no line in `logFileURL`.
- `App/GarminSyncIos/Presentation/Features/Settings/SyncSettingsView.swift` — the Stop button is enabled exactly while `dashboardViewModel.isSyncBusy` is true and calls `stopSync()`; unmet if Stop is disabled during any active stage (`.connecting`/`.requestingFiles`/`.downloadingFiles`/`.processingLocally`/`.exportingToHealthKit`), enabled in `.idle`/`.completed`/`.failed`, or tapping it does not reach `stopSync()`.
- `App/GarminSyncIos/Presentation/Features/Settings/SyncSettingsView.swift` — no ancestor of the Stop button applies a disabled modifier that includes `isSyncBusy`; unmet if the container-level `.disabled(connectionState != .connected || isSyncBusy)` on the Sync/Stop `HStack` (or any equivalent wrapper) survives.
- `App/GarminSyncIos/Domain/UseCases/SyncPipeline.swift` — `.completed` is emitted only from the `.allFilesProcessed` drain confirmation; unmet if `.fileListReceived` or `.exportedToHealthKit` can emit `.completed` from counters while downloads or imports are still outstanding.
- `App/GarminSyncIos/Domain/UseCases/SyncPipeline.swift` — session-over latch: once `.completed` (or `.failed`) is emitted, further `.fileListReceived`, download-progress, and processing events for that session emit nothing; unmet if a late `.fileListReceived` after `.completed` moves the stage back to `.downloadingFiles`.
- `App/GarminSyncIos/Domain/UseCases/SyncPipeline.swift` — an empty file list still completes; unmet if a session that received `.fileListReceived(0)` never reaches `.completed` when `.allFilesProcessed` arrives.
- `App/GarminSyncIosTests/Domain/SyncPipelineTests.swift` — covers completion-waits-for-drain, late-page-after-completion ignored, late-page-during-import re-opens downloading, and empty-list-completes-at-drain; unmet if any of these scenarios is missing.
- `App/GarminSyncIosTests/Presentation/SyncSettingsViewTests.swift` — unit-tests the Stop/Sync disabled predicates (Stop enabled exactly while busy); unmet if the predicates are not covered by a test.

## Tests, validation, and non-goals

- Run the package tests and app tests with the repository's Xcode MCP workflow (never `xcodebuild` directly, per AGENTS.md); if the MCP tools are unavailable, report that instead of falling back. No protocols change, so no sourcery mock regeneration is needed.
- Run `swiftformat --lint .` and `swiftlint`; both must be clean before committing.
- Security/privacy: debug logs under Application Support contain watch file names and sync diagnostics; the toggle stays debug-only (D1) and recording never throws or blocks the sync path (existing design, unchanged).
- Accessibility: the Sync/Stop disabled states are announced by VoiceOver through `.disabled` automatically; no additional work.
- Migrations/rollback/compatibility: no data migrations, configuration, dependencies, or deployment-target changes; rollback is a plain revert of the commit. P13/P14 are self-contained and do not alter `GarminFileSyncService` behavior (D3).
- Documentation: no doc changes required — README.md already documents the debug-logging toggle for debug builds, and P13/P14 are bug fixes with no user-facing concept change. Not applicable, with this reason.
- Rollout: the fixes ship together; the debug toggle defaults to off.
- Out of scope (other roadmap items): P3–P12, P15, S2–S14 remain open for their own routes; the orchestrator may check off the S1/P1/P2/P13/P14 boxes in this file after the commit lands.

## Review candidates — route fix-bluetooth-fallback

Advisory (non-blocking) findings from the code review of the bluetooth-offline
fix (branch `fix/bluetooth-offline-plan`, commit `14fc4e5`). Recorded as
candidates, not scheduled.

- [ ] **C1 — P2: Keep localization catalog regeneration out of feature diffs.** The offline fix's Xcode string extraction rewrote `App/GarminSyncIos/Resources/Localizable.xcstrings` with ~46 unrelated added keys and 8 removed stale keys (verified unreferenced in code). Accept as a regeneration artifact or regenerate the catalog in its own change so feature diffs stay limited to their owning paths.
- [ ] **C2 — P2: Test the DashboardStateUseCase dataDeviceId fallback directly.** No test covers the fallback itself (connected device id vs retained last known id); every view-model test injects the id through mocks, so an inverted or dropped fallback would fail no test. Add a `DashboardStateUseCase` test asserting both branches.
