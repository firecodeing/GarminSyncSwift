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
- [ ] **P3 — P1: Resolve the legacy-flush specification gap.** `App/GarminSyncIos/Data/GarminFileSyncService.swift:317–319` says the legacy sequence is not implemented. The parity plan’s B4/AC-13 requires a default-OFF toggle and legacy sequence when enabled; AC-5 and AC-6 therefore remain unmet. Implement the specified sequence or obtain an explicit spec deviation.
- [ ] **P4 — P1: Resolve the GFDI-ready initialization gap.** `App/GarminSyncIos/Data/GarminFileSyncService.swift:349–352` deliberately omits the supported-file-types, sync-ready, and battery burst required by M2/AC-2. Implement it or record an approved deviation.
- [ ] **P5 — P1: Resolve zero-byte close parity.** `Sources/GarminCore/FileV2TransferHandler.swift:146` fails the item on a zero-byte close, while FLAG-1/AC-18 specifies no terminal result, an occupied slot, and a stalled queue. Implement the specified behavior or document the robust deviation explicitly.
- [ ] **P6 — P1: Resolve unexpected-first-message behavior.** `Sources/GarminCore/FileV2TransferHandler.swift:117` logs and ignores an unexpected first message, while T1/AC-15 requires the transfer to fail and the item to be cleared. Implement the criterion or record an approved deviation.
- [ ] **P7 — P1: Reconcile B3/AC-14 with the newer two-phase flow.** The parity plan requires inline per-file processing in the transfer-completion callback and says a separate batch pass fails the criterion. The newer user requirement explicitly requires downloading all files before importing them. Update the stale roadmap line or obtain a documented exception; do not treat the two-phase implementation as an accidental violation.
- [ ] **P8 — P1: Reconcile stop semantics with the two-phase flow.** `docs/roadmaps/sync-stop-button-plan.md` says the in-flight item finishes and is marked synced, while the implementation leaves it unsynced under the newer download-all-first requirement. Decide the intended stop behavior and update code, tests, and the roadmap consistently.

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
