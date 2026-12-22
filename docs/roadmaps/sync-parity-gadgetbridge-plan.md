# Plan

**Feature: Gadetbridge sync parity for the watch-to-phone file sync (task `sync-parity-gadgetbridge`) — zero behavioral deviations, iOS clean architecture preserved**

Status: planning complete (reworked for exact behavioral parity). Date: 2026-12-21.

Reference implementation: Gadgetbridge (Android) at `/Users/buildmachine/Projects/Gadgetbridge` — `GarminSupport.java`, `ProtocolBufferHandler.java`, `FileSyncServiceHandler.kt`, `FileTransferHandler.java`, `communicator/v2/CommunicatorV2.java`, `FitImporter.java`, `FileType.java`, `GarminUtils.java`, `FileUtils.java`, and the `messages/` package.

## Governing decisions (user interview, rounds 1–3)

1. Full Gadetbridge behavioral parity: add the missing steps M1–M7 AND match Gadetbridge behavior exactly, including its quirks.
2. Zero behavioral deviations going forward. Architecture is explicitly NOT copied: every step is expressed through the iOS clean architecture — use cases, protocols, MVVM, Data/Domain/Presentation separation, and the app's established dependency direction.
3. Processing model: inline per-file processing in the transfer-completion callback (user-confirmed in the correction round; matches Gadetbridge's V2 path, which calls `FitImporter.importFile` inline in `downloadFileFromServiceV2.onClose`).
4. Scope: communicator v2 only. Push/control features (notifications, music, alarms, calendar, watchapps, HTTP proxying, time sync, device settings, app-info request, pair/setup events) and the RFCOMM fallback are out of scope per the user's explicit scope statement — listed under Scope notes, not decided silently.
5. Every case where exact parity means replicating an apparent Android bug, quirk, or risky behavior was flagged in the "Parity flags" table — none was decided silently.
6. Parity flags resolved in round 4 (user-confirmed): FLAG-1, FLAG-2, FLAG-3, FLAG-4, FLAG-7, FLAG-8 are REPLICATED exactly (confirmed); FLAG-5 (100 MiB transfer caps), FLAG-6 (robust range-based reassembly), FLAG-9 (no mark-synced on persist-section failure) are KEPT ROBUST as the only three documented deviations from exact parity (confirmed) — safety, robustness, and correct sync state.

## Architecture principle (how parity is expressed in iOS)

1. Protocol/GFDI message types and the V1/V2 transfer machinery live in `GarminCore`/`GarminProtobuf` — the existing iOS protocol-library pattern.
2. Session orchestration stays in `GarminFileSyncService` (Data layer), behind the existing `GarminFileSyncRepository` protocol, driven by `SyncPipelineUseCase` (Domain layer). No Android-style monolith (`GarminSupport`) is introduced.
3. New capabilities — the legacy-flush setting, the file export directory, transient persist-failure alerts — are added as Domain protocols and use cases with Data implementations, surfaced through the existing SwiftUI view models. Android's class layout is never copied.
4. Where parity and architecture could conflict, the clean architecture wins and identical behavior is achieved through iOS patterns: Android's `runWhenUploadIdle` deferred send is a no-op for iOS (there is no upload queue); Android's synchronous `FitImporter.importFile` on the BLE thread becomes the existing async `processDownloadedFile` pipeline — the observable order of operations (parse → persist/export → mark-synced → HealthKit) is identical.

## Confirmed behavioral parity items

### B1 — No retry; failure reporting matches Android exactly

Android V2 failure semantics, verified in source:

1. Failed `PullItemResponse` (result != SUCCESS): warn log; current item cleared; the next file is requested at the next incoming GFDI packet. No retry, no failed-file summary anywhere in Android.
2. Transfer failures in `downloadFileFromServiceV2.onClose`: zero bytes → warn log + early return WITHOUT clearing the current item (stall — FLAG-1); inflate failure → error log, item cleared, continue; import/parse exception → error log ("Failed to parse file as fit"), item cleared, continue, no mark-synced.
3. Failure reporting split: protocol-level failures (pull, transfer, parse, export-write IOException) are log-only. Persistence errors inside the importer produce a user-visible toast in Android (GB.toast, e.g. "Error saving FIT samples") and Android still marks the file synced (FLAG-9). iOS keeps the transient alert but does NOT mark synced on persist-section failure — the item remains unsynced and is pulled again on the next sync (FLAG-9, documented deviation: correct sync state).

iOS parity changes in `GarminFileSyncService`:

1. Remove the retry machinery (`maxTransferRetries`, `retryItemKey`, `retryCount`, `handleTransferFailure`, `resetRetryTracking`) and the `failedFileNames` collection; remove the `.filesFailedToSync` latch emission from `SyncPipelineUseCase` (Android has no summary alert — the sync reaches `.completed` at drain even with failed files).
2. Remove the sleep-data-without-session special case (Android's importer imports whatever records parse; there is no equivalent gate).
3. Persist-section failures emit a transient, non-latching user-visible alert through the app's presentation pattern (Android GB.toast equivalent) plus the error log; the alert does not latch the pipeline failure state (Android's toast does not affect sync state). Parse/transfer/pull failures are log-only.

### B2 — Mark-synced right after successful download+import

Android `downloadFileFromServiceV2.onClose` order: inflate → import (FitImporter inline for FIT files) or export-directory write (non-FIT) → `markSynced(gdiFile)` (gated only on `keepActivityDataOnDevice`, default false) → clear the current item. Parse exceptions and export-write IOExceptions skip the mark-synced and clear the item; persist-section failures inside the importer are swallowed with a toast and Android still marks the file synced (FLAG-9).

iOS parity order in `processDownloadedFile`: parse → persist (SwiftData) or export-directory write (non-FIT, see A5) → mark-synced (`ModifyFlagsRequest` setFlags [42405]) → HealthKit export best-effort (log-only on failure; Android has no HealthKit — this iOS-side export does not gate the synced state). On persist-section failure the transient alert is emitted and mark-synced is SKIPPED — the item remains unsynced and is pulled again on the next sync (FLAG-9, documented deviation: correct sync state); parse exceptions and export-write IOExceptions likewise skip the mark-synced. No keep-activity-data gate in iOS (matches Android with that preference at its default false — FLAG-8 covers the preference itself). The `fetchUnknownFiles` gate inside `markSynced` is kept (matches Android).

### B3 — Processing model UNCHANGED (user-confirmed)

Inline per-file processing in the transfer-completion callback (`processDownloadedFile`), matching Android's inline `FitImporter.importFile` in `onClose`. The pending-file queue + `FitAsyncProcessor` batch pass in Android's `processDownloadQueue` is fed only by V1 downloads and watch-pushed ECG files — unreachable in the v2-only flow — and is NOT ported.

### B4 — Legacy GFDI sync start, with the toggle ported (reworked A4)

Android `onFetchRecordedData` → (TYPE_SYNC only) `requestBatteryUpdate()` → `fileTransferHandler.nextSyncStep(GB_PULL)`:

1. `PREF_GARMIN_LEGACY_SYNC_FLUSH` = true (Android default) → legacy sequence: `FilterMessage(ONLY_NEW_3)` (garminMessage 5007, type byte 3) → on `FilterStatusMessage` → `SupportedFileTypesMessage` (5031, empty body) → on `SupportedFileTypesStatusMessage` (only when the previous state was FilterStatus, otherwise "not relevant" and nothing is sent) → `DownloadRequestMessage(fileIndex 0, dataSize 0, REQUEST_TYPE.NEW, crcSeed 0, dataOffset 0, requestFlags 0)` → directory chunks accumulate in the V1 `FileTransferHandler` → on directory complete, in new-sync-protocol mode the entries are ignored and the V2 `ItemListRequest` is sent (`FileSyncServiceHandler.requestFileList()`: excludeAllFlags/getFlags = synced UUID 42405, cursor/session pagination). `FileAvailableMessage` with a DIRECTORY entry triggers the same V2 file list request; other entry types are logged and ignored.
2. `PREF_GARMIN_LEGACY_SYNC_FLUSH` = false + new sync protocol → direct V2 `ItemListRequest` (Android #6700 warn path), skipping the legacy sequence entirely.

iOS parity: port the toggle as an app setting through the clean-architecture settings pattern (Domain protocol + persisted store + a toggle in `SyncSettingsView`, following the app's existing settings toggles), default OFF per the follow-up user decision (some watch firmwares freeze on the legacy sync request, #6700). When OFF (the default), the sync start sends the V2 `ItemListRequest` directly; enabling the toggle runs the legacy sequence. Watch-initiated paths: sync button → `onFetchRecordedData(TYPE_ALL)` → NO battery request, start per the toggle (M5 fix); `SynchronizationMessage` with `shouldProceed` → `nextSyncStep(GFDI_Synchronization)` → `FilterMessage`. `runWhenUploadIdle`'s deferred send is a no-op for iOS (no upload queue exists).

### M1 — Device-information reply (reworked A7)

When a `DeviceInformationMessage` (5024) arrives, send the reply through the existing `DeviceInformationMessage.makeReplyPacket`, carrying the REAL identity like Android: bluetoothName = the device's Bluetooth name (iOS `UIDevice.current.name`; Android uses the BluetoothAdapter name and falls back to a fixed name when blank — iOS falls back to the app name the same way), manufacturer = "Apple" (Android `Build.MANUFACTURER`), device = model (`UIDevice.current.model`; Android `Build.DEVICE`). Protocol version 150 and the remaining fields are already ported. The watch's advertised `maxPacketSize` from the same message is forwarded to the protobuf handler (M6). The real device name is sent per the user's explicit no-deviations decision, overriding the earlier generic-identity assumption.

### M2 — GFDI-ready initialization (reworked A6)

Wire `CommunicatorV2.onGFDIReady` (once per connection, flag reset on disconnect/communicator replacement). On GFDI ready send, matching Android `completeInitialization`'s sync-relevant messages: `SystemEventMessage(.syncReady)` (raw 8), a `RemoteDeviceBatteryStatusRequest`, and `SupportedFileTypesMessage` (5031). The remaining init messages (SetDeviceSettingsMessage, time sync, app-info request, first-connect PAIR_COMPLETE/SYNC_COMPLETE/SETUP_WIZARD_COMPLETE) are push/control features explicitly out of scope per the user's scope statement (Scope notes). The parked sync start (M3) runs on GFDI ready. Trigger-point note: Android sends these at capabilities-resolved (after the device-information exchange); iOS sends them at GFDI-ready because it has no capability-resolution layer (out of scope) — the message set is identical.

### M3 — Parked sync start retried on GFDI ready

A sync start requested before the GFDI service is registered is parked (`pendingFileListRequest`) and runs when `onGFDIReady` fires. Android never drops the request because fetch is gated on the device being initialized (GFDI registered during `initializeDevice`).

### M4 — SYNC_COMPLETE system event at queue drain

At drain, send `SystemEventMessage(.syncComplete)` (raw 0) to the watch first, then emit the pipeline completion event (`.allFilesProcessed`, reshaped per B1). The `resetSyncedFlags` debug flow keeps its current drain suppression and is unchanged.

### M5 — Watch-initiated sync (reworked)

- Sync button (`syncButtonNotification`): Android calls `onFetchRecordedData(TYPE_ALL)` → NO battery request (only TYPE_SYNC requests one) → start per the legacy-flush toggle. iOS: `FileSyncServiceHandler` invokes an `onSyncButtonPressed` callback; the service starts the sync session WITHOUT a battery status request, per the toggle. No session-active guard (FLAG-4).
- `SynchronizationMessage` with `shouldProceed == true` → `nextSyncStep(.gfdiSynchronization)` → `FilterMessage(ONLY_NEW_3)`; `false` → no outgoing message.

### M6 — Outgoing protobuf chunking, ProtobufStatusMessage continuation, maxPacketSize, ack semantics (reworked A9/A10)

1. `maxChunkSize` (default 375) is set from the device-information max packet size as `maxPacketSize - 20` UNCONDITIONALLY when device information arrives (Android applies it unconditionally via `MaxPacketSizeDeviceEvent`; the > 20 guard is removed per the user's A9 directive — see FLAG-2 for the ≤ 20 edge).
2. `wrap(_:)` chunks payloads larger than `maxChunkSize`: the first chunk is sent (dataOffset 0, protobufDataLength = maxChunkSize, totalProtobufLength = full count) and the remainder is stored per requestId, overwriting any existing entry for that requestId (Android stores new messages beginning at offset 0 and overwrites old ones).
3. Incoming `ProtobufStatusMessage`: on `isOK` with a stored fragment for the requestId — if `status.dataOffset + maxChunkSize >= totalLength` the fragment is removed (fully acknowledged); otherwise the next chunk (start = `status.dataOffset + maxChunkSize`, garminMessage = the status message's originalMessage, mirroring Android `getNextChunk`) is sent as the follow-up. On non-OK status: NO action, the fragment is kept (Android ignores non-OK statuses; the cleanup-on-failure assumption is removed — FLAG-3).
4. Ack semantics: the packet order per incoming message mirrors Android `onMessage` (elaborate → ack → reply → followup → queue processing) so the ack reflects the processing outcome: processed (`fileAccessService` or `deviceStatusService`) → generic ACK for complete messages or `ProtobufStatusMessage` KEPT/NO_ERROR for chunks; unprocessable Smart → `ProtobufStatusMessage` with chunkStatus `.discarded` and statusCode `.unknownRequestId`. Wire formats verified byte-identical to Android.
5. Incoming reassembly keeps iOS's robust range-based merging (FLAG-6, documented deviation): chunks with misaligned dataOffsets or for unknown requestIds never complete and are dropped without crashing — Android's `IllegalArgumentException`/NPE paths are not replicated (user-confirmed).

### M7 — File-access sub-message handling and ItemListResponse status

Log-only branches for `modifyFlagsResponse`, `itemUpdatedNotification`, `resourceUpdateNotification` (Android logs them, no action); a warning for unhandled file-access sub-messages (Android `LOG.warn("Unhandled file sync service")`); a warning on non-SUCCESS `ItemListResponse` status while still processing its items (Android behavior).

### T1 — Transfer first-message validation

The first message on a transfer service must start with `00 00 00`: it is skipped and not buffered; if it does not, the transfer aborts with a failed result, the item is cleared, and the queue continues (Android clears `currentlyDownloading` on "Got unexpected first message"). The empirical probe showed the iOS inflator tolerates the leading bytes today, so skipping changes no successful download; the check adds Android's abort behavior.

### A5 — Export directory for non-FIT downloads (reworked — newly included for parity)

Android `downloadFileFromServiceV2.onClose` saves non-FIT downloads to a writable export directory. This path is reachable under DEFAULT preferences: pull=true non-FIT types (GOLF_SCORECARD, KPI, BACKUP_PRIMARY, BACKUP_SUPPLEMENTARY, GPSData — `FileType.FILETYPE` entries with `pull = true` and type ≠ 128) are pulled by the V2 file list, and `isFitFile()` is false for them. Android writes the inflated bytes to `<typeName>/<yyyy>/<typeName>[_<timestamp>][_<uuidSuffix>].<extension>` (`GarminUtils.buildExportPath`: typeName directory, year subdirectory, filename with optional timestamp and UUID suffix), fileDate from `modifiedTime` or the uid upper 32 bits, extension from content sniffing (`FileUtils.guessFileExtension`: XML/GPX/ZIP/FIT magic headers, else "bin"), overwriting existing files and setting lastModified. iOS parity, expressed through clean architecture: a Domain repository protocol (e.g. `GarminFileExportRepository`) with a Data implementation writing to the app's export directory, invoked from the per-file processing step; non-FIT bytes are written there instead of being discarded, then mark-synced (B2).

## Parity flags — final decisions (user-confirmed, round 4)

Exact parity replicates the following Android behaviors, with the user's round-4 confirmation per flag. FLAG-1/2/3/4/7/8 are REPLICATED exactly; FLAG-5/6/9 are the only three documented deviations (kept robust).

| ID | Android behavior | Final decision (user-confirmed round 4) |
|---|---|---|
| FLAG-1 | Zero-byte transfer close → warn log + early return WITHOUT clearing the current item | REPLICATED (confirmed): `FileV2TransferHandler.onClose` with zero buffered bytes produces no terminal result, leaving the transfer slot occupied — the queue stalls (no next file, no drain, no SYNC_COMPLETE) until disconnect/reconnect resets state. |
| FLAG-2 | `maxChunkSize = maxPacketSize - 20` applied unconditionally | REPLICATED (confirmed): when the watch advertises maxPacketSize ≤ 20 the value goes negative and Android's chunk split throws (subarray exception) — replicated per the A9 directive. |
| FLAG-3 | Outgoing chunk fragments kept on non-OK status, not cleaned on reset | REPLICATED (confirmed): potential unbounded map growth if the watch never acknowledges — replicated per the A10 directive. |
| FLAG-4 | No session-active guard | REPLICATED (confirmed): a sync button press or `SynchronizationMessage` during an active session re-runs the sync-start sequence (re-entrant start mid-session), exactly like Android. |
| FLAG-5 | Android's V2 transfer path has NO size caps: unbounded `ByteArrayOutputStream` buffering in `onMessage` and uncapped `Inflater` output in `CompressionUtils.inflate` | DEVIATION — KEPT ROBUST (confirmed): iOS's 100 MiB caps on buffered and inflated data are RETAINED; removing them would expose a memory-exhaustion risk from a malicious peripheral. Documented deviation for safety. |
| FLAG-6 | Android's protobuf reassembly throws `IllegalArgumentException` on misaligned chunk offsets and dereferences a null fragment (NPE) on a chunk with dataOffset > 0 for an unknown requestId | DEVIATION — KEPT ROBUST (confirmed): iOS's robust range-based reassembly is RETAINED; misaligned offsets and unknown requestIds never complete and are dropped without crashing. Android's crash paths are not replicated. |
| FLAG-7 | `processDownloadQueue()` called only at the end of an incoming GFDI message | REPLICATED (confirmed): after a transfer's `onClose` clears the current item, the next pull is requested at the NEXT incoming GFDI packet — the sync can pause between files until the watch sends another GFDI message, same as Android. |
| FLAG-8 | `fetchUnknownFiles` / `keepActivityDataOnDevice` preferences and the DEVICE_XML V1 download path (with `alreadyDownloaded` dedup and `SetFileFlagsMessage.ARCHIVE`) reachable only with non-default preferences or the debug fetch | REPLICATED as default-preferences behavior (confirmed): these preference-gated paths are NOT ported; iOS matches Android's default-preferences behavior. Porting them remains a scope addition. |
| FLAG-9 | `FitImporter.importFile` swallows persist-section exceptions with a GB.toast and returns normally — Android still sends mark-synced | DEVIATION — KEPT ROBUST (confirmed): on persist-section failure iOS emits the transient alert but does NOT mark the item synced — the item remains unsynced and is pulled again on the next sync. Documented deviation for correct sync state. |

## Scope notes (explicit exclusions per the user's scope statement — not silent deviations)

| Item | Status |
|---|---|
| Push/control init messages (SetDeviceSettingsMessage, time sync, app-info request, first-connect PAIR_COMPLETE/SYNC_COMPLETE/SETUP_WIZARD_COMPLETE) | Out of scope per the user's scope statement (push/control features). |
| RFCOMM classic-Bluetooth fallback | Not portable to iOS (no Classic Bluetooth API) — documented platform limitation per ROADMAP.md. |
| MTU 515 request | Android requests MTU 515; iOS has no MTU request API (CoreBluetooth negotiates automatically) — platform limitation already documented in ROADMAP.md. |
| `runWhenUploadIdle` deferred send | No-op for iOS (no upload queue exists); the FilterMessage is sent directly. |
| Init trigger point (capabilities-resolved vs GFDI-ready) | iOS sends the init messages at GFDI-ready (earliest usable point); Android sends them at capabilities-resolved. Identical message set; iOS has no capability-resolution layer (out of scope). |
| Async persistence timing | iOS `processDownloadedFile` is async (SwiftData); Android's import is synchronous on the BLE thread. The observable order of operations is identical. |

## Affected files and dependencies (clean architecture)

| File | Change |
|---|---|
| `Sources/GarminCore/FilterMessage.swift`, `SupportedFileTypesMessage.swift`, `FilterStatusMessage.swift`, `SupportedFileTypesStatusMessage.swift` | NEW protocol message ports (GarminCore is the iOS protocol-library pattern); wire formats verified against Android |
| `Sources/GarminCore/GFDIParser.swift` | `.response` cases for originalMessage `.filter` and `.supportedFileTypesRequest` |
| `Sources/GarminCore/FileTransferHandler.swift` | sync-start state machine (`FileFetchState`, `nextSyncStep`), watch-initiated message cases, directory-received callback, `MessageHandler` conformance (non-throwing entry point) — protocol layer |
| `Sources/GarminCore/FileV2TransferHandler.swift` | first-message check (T1); zero-byte close produces no terminal result (FLAG-1); size caps KEPT (FLAG-5, documented deviation) |
| `Sources/GarminCore/ZlibInflator.swift` | output cap KEPT (FLAG-5, documented deviation) |
| `Sources/GarminCore/ProtobufMessage.swift` / `ProtobufStatusMessage.swift` | ack-variant support (DISCARDED/UNKNOWN_REQUEST_ID); wire formats already verified identical to Android |
| `Sources/GarminProtobuf/ProtobufMessageHandler.swift` | outgoing chunking with Android's fragment lifecycle (M6, FLAG-3), unconditional `setMaxPacketSize` (FLAG-2), `ProtobufStatusMessage` continuation, processed-flag for ack semantics, robust range-based reassembly kept (FLAG-6, documented deviation) |
| `Sources/GarminProtobuf/FileSyncServiceHandler.swift` | M7 sub-message handling + item-list status warning, `onSyncButtonPressed` callback (M5) |
| `Sources/GarminCore/CommunicatorV2.swift` | no change needed — `onGFDIReady` already exists; wiring only |
| `App/GarminSyncIos/Data/GarminFileSyncService.swift` | session orchestration behind `GarminFileSyncRepository`: M1–M5, B1, B2, B4, T1; onGFDIReady wiring; packet order (elaborate → ack → reply → followup → queue processing); queue advance at GFDI packets only (FLAG-7) |
| `App/GarminSyncIos/Data/Repositories/BLEGarminRepository.swift` | wire `communicator.onGFDIReady` when the communicator is created |
| `App/GarminSyncIos/Domain/Repositories/` (new protocols) | legacy-flush setting protocol (B4 toggle); file-export repository protocol (A5); transient-alert presentation protocol (B1) |
| `App/GarminSyncIos/Domain/UseCases/` (new use cases) | setting read/write for the toggle; export invocation; alert emission — Domain layer |
| `App/GarminSyncIos/Data/` (new implementations) | export-directory writer (A5); settings store for the toggle; alert presenter |
| `App/GarminSyncIos/Presentation/Features/Settings/SyncSettingsView.swift` | legacy-sync-flush toggle following the app's existing settings toggles |
| `App/GarminSyncIos/Domain/UseCases/SyncPipeline.swift` + `Domain/Entities/` | event reshaping per B1 (`.allFilesProcessed` without failed list; `.filesFailedToSync` latch emission removed) — architecture note, not a deviation |
| Tests (`Tests/GarminCoreTests/`, `App/GarminSyncIosTests/`) | new message/state-machine/chunking/first-message/export tests; update retry- and sync-button-related tests to parity behavior |

Dependencies: none new. No configuration or secrets. The export directory writes user data to the app's local file system only — no network, no secrets.

## Data and control flow (end to end, parity-exact)

1. Trigger: phone sync (TYPE_SYNC equivalent → battery status request + start per toggle), watch sync button (TYPE_ALL equivalent → start per toggle, NO battery request), or watch `SynchronizationMessage` (`shouldProceed` → filter step).
2. GFDI not registered yet → start parked; on GFDI ready (once per connection): `SystemEventMessage(.syncReady)` + battery status request + `SupportedFileTypesMessage`, then the parked start runs (M2/M3).
3. Sync start per the legacy-flush toggle (B4): legacy sequence (filter → supported types → directory → V2 file list) or direct V2 `ItemListRequest`.
4. File list pages → `conditionallyDownload` → pending queue; strictly one pull at a time (`PullItemDataRequest` priority 24, MULTILINK_TRANSPORT_PIPE, offset 0, compressionWindow 15) only when no pull and no transfer are in flight.
5. Pull success → transfer handle → `startTransfer` → request frame `00 00 handleLE16 00 00` → first message `00 00 00` skipped (T1) → chunks buffered (100 MiB cap kept, FLAG-5 deviation) → on close → inflate (100 MiB output cap kept, FLAG-5 deviation).
6. Per file (B3 inline): FIT → parse + persist (on persist-section failure: transient alert, NO mark-synced, item stays unsynced — FLAG-9 deviation); non-FIT → export-directory write (A5); then mark-synced (B2); then HealthKit export best-effort (iOS-only addition, does not gate the synced state). Parse exception or export-write failure → log only, no mark-synced, item cleared, continue.
7. Queue advance and drain check (SYNC_COMPLETE + completion event) happen at the next incoming GFDI packet (FLAG-7). Zero-byte close stalls the session (FLAG-1).

Packet order per incoming GFDI message (mirrors Android `onMessage`): parse/log → handlers elaborate (follow-up computed, processing outcome recorded) → ack (processing-derived for protobuf) → reply (device-information reply, M1) → follow-up → queue processing (downloaded events, pending downloads, download queue, awaiting handles, drain check).

## State transitions

- Sync session: idle → requestingFileList (parked if the GFDI service is not registered) → legacy start or direct V2 list (per toggle) → fileListReceived → downloadingFiles (one pull at a time) → processingLocally/exportingToHealthKit per file → completed at drain (after SYNC_COMPLETE) or failed (session-level errors only, e.g. `.encodingFailed`; per-file failures no longer latch a failure).
- `FileFetchState`: gbPull → gfdiSynchronization → gfdiFilterStatus → gfdiSupportedFileTypesStatus → (directory download) → V2 file list. `gfdiSupportedFileTypesStatus` only advances from `gfdiFilterStatus`.
- Transfer: registered → connected (request frame written) → streaming (first message validated per T1) → closed (inflate → result) or registration-failed/overflow → failed result → item cleared, next file at the next GFDI packet.

## Error handling (failure matrix — matches Android exactly)

| Failure | Android behavior | iOS plan |
|---|---|---|
| PullItemResponse result != SUCCESS | warn log; current item cleared; continue at next GFDI packet | warn log; item removed from queue; continue; no retry, no event (B1) |
| Transfer zero-byte close | warn log + early return, item NOT cleared (stall — FLAG-1) | warn log; no terminal result; slot stays occupied; stall until reset (FLAG-1) |
| Inflate failure | error log; item cleared; continue | error log; failed result; item cleared; continue |
| First transfer message not `00 00 00...` | error log "unexpected first message"; item cleared; continue | error log; failed result; item cleared; continue (T1) |
| Parse exception / export-write IOException | error log; item cleared; no mark-synced; continue | error log; item cleared; no mark-synced; continue (B1/B2) |
| Persist-section failure inside importer | GB.toast; importFile returns normally; mark-synced STILL sent (FLAG-9) | transient non-latching alert + error log; NO mark-synced — item stays unsynced, pulled again next sync (FLAG-9, documented deviation) |
| Oversized transfer data (> 100 MiB buffered or inflated) | no cap in Android's V2 path — unbounded buffering/inflate | 100 MiB caps reject and fail the transfer (FLAG-5, documented deviation) |
| Misaligned or unknown-requestId protobuf chunks | Android throws IllegalArgumentException / NPE (FLAG-6) | robust range checks: chunks never complete and are dropped without crashing (FLAG-6, documented deviation) |
| HealthKit export failure | n/a (no HealthKit in Android) | error log only; item already marked synced (B2) — iOS-only addition |
| ItemListResponse status != SUCCESS | warn log; items still processed | warn log; items still processed (M7) |
| Unprocessable protobuf Smart | ack DISCARDED/UNKNOWN_REQUEST_ID | same (M6) |
| Unhandled file-access sub-message | warn log | warn log (M7) |
| FilterStatus/SupportedFileTypesStatus non-ACK | compatibility fix; continue to next step | same (B4 message ports) |

## Security and privacy

- FLAG-5 (documented deviation, confirmed): the 100 MiB caps on buffered and inflated transfer data are KEPT — Android's V2 path has no caps, but removing them would expose a memory-exhaustion risk from a malicious peripheral.
- FLAG-2/FLAG-3 (replicated, confirmed): the unconditional `maxChunkSize` formula and fragment lifecycle replicate Android's edge behaviors. FLAG-6 (documented deviation, confirmed): robust range-based reassembly is kept — Android's crash paths are not replicated.
- No secrets, keys, or credentials are involved; the GFDI auth handshake carries no key material (pairing relies on iOS BLE bonding, unchanged).
- The device-information reply carries the real device/Bluetooth identity per the user's explicit no-deviations decision (M1).
- The export directory (A5) writes user data to the app's local file system only; no network, no secrets.
- HealthKit and SwiftData persistence are unchanged; no new data leaves the device beyond what the sync protocol already exchanges.

## Accessibility

Not applicable: no UI layout, interaction, or visual changes beyond a new settings toggle and transient alerts, both following the app's existing presentation patterns. Pipeline stages keep their existing kinds; only event payloads are reshaped (B1). Reason: the change is protocol-level.

## Migrations and rollback

- No SwiftData schema change (Persistence models untouched); no configuration or secret changes; no dependency changes.
- The export directory is new file output (no migration). Rollback is a plain revert of the route commit; files already written stay written, and watch-side synced flags stay set (no watch-side rollback is possible — same as any sync behavior change).

## Compatibility

- Legacy sync start risk #6700 (some firmwares freeze on the legacy sync request): the toggle is now ported (B4), so the user can disable the legacy flush exactly like Android; **the app default is now OFF (follow-up user decision after #6700 was confirmed on a real watch): the sync starts with the direct V2 file list unless the user enables the legacy flush in Settings → Sync**, deviating from Android's default to avoid the firmware freeze.
- Compatibility fixes ported from Android: FilterStatus/SupportedFileTypesStatus non-ACK handling continues to the next step (official-client behavior).
- V2-only scope per `ROADMAP.md`: devices without the new sync protocol are out of scope (the iOS app has no V1 communicator); the RFCOMM fallback remains a documented platform limitation.
- Wire formats of all ported messages were verified byte-identical to Android (envelope pattern, `ProtobufStatusMessage` packet layout, `SystemEventType` raw values matching Android ordinals, `buildExportPath` naming).

## Tests

New tests: `Tests/GarminCoreTests/` — golden vectors for FilterMessage/SupportedFileTypesMessage packets and FilterStatus/SupportedFileTypesStatus parsing incl. compatibility-fix paths; `FileTransferHandler` sync-start state-machine tests (gbPull → filter → supported types → directory request; "not relevant" guard; toggle on/off); `ProtobufMessageHandler` outgoing-chunking tests (chunk boundaries, fragment lifecycle per FLAG-3, ProtobufStatusMessage continuation, DISCARDED ack, unconditional maxChunkSize per FLAG-2) plus robust-reassembly tests (misaligned offsets and unknown requestIds dropped without crashing, per FLAG-6); `FileV2TransferHandlerTests` first-message checks, the zero-byte stall per FLAG-1, and cap-rejection tests per FLAG-5; export-directory naming tests (buildExportPath-equivalent paths, content sniffing).

Updated tests: `FileSyncServiceHandlerTests` / `ProtobufMessageHandlerTests` (sync-button callback instead of the unread flag; sub-message handling); `App/GarminSyncIosTests/Data/GarminFileSyncServiceTests.swift` (no-retry skip on first failure, mark-synced after import regardless of HealthKit outcome, parked start sent on GFDI ready, SYNC_READY/SYNC_COMPLETE emission, legacy start sequence end-to-end with a mock transport, queue advance at GFDI packets per FLAG-7, persist-failure alert + no mark-synced per FLAG-9); `SyncPipeline` tests (event reshaping per B1).

Validation commands for the build/test stages: `swift build` and `swift test` at the package root (CI runs on Linux and macOS); app target via the Xcode MCP tools per `AGENTS.md` (`mcp_xcode.BuildProject`, `mcp_xcode.RunAllTests`); `swiftformat --lint .` and `swiftlint` before commit per `AGENTS.md`.

## Documentation

- `ROADMAP.md`: check off the implemented Phase 1/Phase 3 items (outgoing protobuf chunking; FilterMessage/SupportedFileTypesMessage and status ports; sync lifecycle events sync-ready/sync-complete; download queue management; export directory for non-FIT files) — concept-level checkbox updates only.
- `docs/ARCHITECTURE.md` (or `docs/architecture/ble-transport.md`): add a short concept-level paragraph on the sync session flow in clean-architecture terms (legacy GFDI start or direct V2 list per setting → sequential pulls → inline parse/persist/export → mark-synced → sync-complete). Do not copy file inventories, symbol names, or config values into docs/ — onboarding overviews only.

## Rollout

No migration step. Behavior changes take effect on the next sync session: the sync starts per the legacy-flush setting, per-file failures are log-only or transient alerts (no retry alerts, no summary; persist failures leave the item unsynced per FLAG-9), non-FIT files are written to the export directory, files are marked synced right after successful import, and the watch receives SYNC_READY/SYNC_COMPLETE. Rollout is via the normal route commit and merge.

## Owning paths

- `Sources/GarminCore/FilterMessage.swift`
- `Sources/GarminCore/SupportedFileTypesMessage.swift`
- `Sources/GarminCore/FilterStatusMessage.swift`
- `Sources/GarminCore/SupportedFileTypesStatusMessage.swift`
- `Sources/GarminCore/GFDIParser.swift`
- `Sources/GarminCore/FileTransferHandler.swift`
- `Sources/GarminCore/FileV2TransferHandler.swift`
- `Sources/GarminCore/ZlibInflator.swift`
- `Sources/GarminCore/ProtobufMessage.swift`
- `Sources/GarminCore/ProtobufStatusMessage.swift`
- `Sources/GarminProtobuf/ProtobufMessageHandler.swift`
- `Sources/GarminProtobuf/FileSyncServiceHandler.swift`
- `App/GarminSyncIos/Data/GarminFileSyncService.swift`
- `App/GarminSyncIos/Data/Repositories/BLEGarminRepository.swift`
- `App/GarminSyncIos/Domain/Repositories/`
- `App/GarminSyncIos/Domain/UseCases/`
- `App/GarminSyncIos/Data/`
- `App/GarminSyncIos/Presentation/Features/Settings/SyncSettingsView.swift`
- `App/GarminSyncIos/Domain/UseCases/SyncPipeline.swift`
- `App/GarminSyncIos/Domain/Entities/FileProcessingEvent.swift`
- `App/GarminSyncIos/Domain/Entities/GarminSyncError.swift`
- `Tests/GarminCoreTests/`
- `App/GarminSyncIosTests/`

## Acceptance criteria

- AC-1 (M1): owner `App/GarminSyncIos/Data/GarminFileSyncService.swift` + `Sources/GarminCore/DeviceInformationMessage.swift` — when a `DeviceInformationMessage` (5024) arrives, a response packet from `makeReplyPacket` (protocol version 150, real device identity) is sent; the criterion fails if a device-information packet is received and no reply packet is sent.
- AC-2 (M2): owner `App/GarminSyncIos/Data/GarminFileSyncService.swift` + `Sources/GarminCore/CommunicatorV2.swift` — on GFDI registration (once per connection), a `SystemEventMessage` with eventType `syncReady` (raw 8), a `RemoteDeviceBatteryStatusRequest`, and `SupportedFileTypesMessage` (5031) are sent; the criterion fails if GFDI registration completes and any of the three is missing.
- AC-3 (M3): owner `App/GarminSyncIos/Data/GarminFileSyncService.swift` — when a sync start is requested before the GFDI service is registered, it is parked and runs when `onGFDIReady` fires; the criterion fails if the start sequence is never sent after an early request.
- AC-4 (M4): owner `App/GarminSyncIos/Data/GarminFileSyncService.swift` — at queue drain, a `SystemEventMessage` with eventType `syncComplete` (raw 0) is sent to the watch before the completion event; the criterion fails if the queue drains without the syncComplete packet.
- AC-5 (M5): owner `Sources/GarminProtobuf/FileSyncServiceHandler.swift` + `App/GarminSyncIos/Data/GarminFileSyncService.swift` — when a `syncButtonNotification` arrives, the sync-start sequence begins with `FilterMessage` (5007) and NO battery status request precedes it (Android TYPE_ALL); the criterion fails if a battery request precedes the watch-initiated `FilterMessage` or no `FilterMessage` follows.
- AC-6 (M5): owner `Sources/GarminCore/FileTransferHandler.swift` — a `SynchronizationMessage` with `shouldProceed == true` produces `FilterMessage(ONLY_NEW_3)`; `false` produces no outgoing message; the criterion fails if either case produces the wrong output.
- AC-7 (M6): owner `Sources/GarminProtobuf/ProtobufMessageHandler.swift` — a Smart payload larger than `maxChunkSize` is sent as a first chunk (dataOffset 0, protobufDataLength = maxChunkSize, totalProtobufLength = full count) with the remainder stored per requestId; the criterion fails if the whole payload is sent in one message above maxChunkSize.
- AC-8 (M6): owner `Sources/GarminProtobuf/ProtobufMessageHandler.swift` — on an isOK `ProtobufStatusMessage` for a stored fragment, the next chunk (start = dataOffset + maxChunkSize) is sent, or the fragment is removed when fully acknowledged; on non-OK status the fragment is kept with no action; the criterion fails if a continuation chunk is missing or a non-OK status discards the fragment.
- AC-9 (M6): owner `Sources/GarminProtobuf/ProtobufMessageHandler.swift` + `App/GarminSyncIos/Data/GarminFileSyncService.swift` — an unprocessable incoming protobuf Smart is acked with chunkStatus `.discarded` (1) and statusCode `.unknownRequestId` (100), and `maxChunkSize` is set to maxPacketSize − 20 unconditionally when device information arrives; the criterion fails if a KEPT/NO_ERROR ack is sent for an unprocessable Smart or the unconditional formula is not applied.
- AC-10 (M7): owner `Sources/GarminProtobuf/FileSyncServiceHandler.swift` — `modifyFlagsResponse`, `itemUpdatedNotification`, and `resourceUpdateNotification` are logged with no reply and no state change; a non-SUCCESS `ItemListResponse` status is logged while its items still enter the download queue; the criterion fails if items are dropped on a failed status.
- AC-11 (B1): owner `App/GarminSyncIos/Data/GarminFileSyncService.swift` + `App/GarminSyncIos/Domain/UseCases/SyncPipeline.swift` — a failed pull or transfer skips the item on first failure (no re-queue, no retry counter, no `.filesFailedToSync` alert) and the session still reaches `.completed` at drain; the criterion fails if the same file is re-requested within the session or a failure summary alert appears.
- AC-12 (B2): owner `App/GarminSyncIos/Data/GarminFileSyncService.swift` + `Sources/GarminProtobuf/FileSyncServiceHandler.swift` — after a successful parse + persist or export-directory write, a `ModifyFlagsRequest` with setFlags [42405] is sent immediately regardless of the HealthKit outcome; on parse exception or export write failure no mark-synced is sent; the criterion fails if the mark-synced request is gated on HealthKit success or missing after a successful import.
- AC-13 (B4): owner `Sources/GarminCore/FileTransferHandler.swift` + new message types in `Sources/GarminCore/` — with the legacy-flush setting on, the outgoing sequence is `FilterMessage`(5007, type 3) → on `FilterStatusMessage` `SupportedFileTypesMessage`(5031) → on `SupportedFileTypesStatusMessage` `DownloadRequestMessage`(fileIndex 0, .new) → on directory complete the V2 `ItemListRequest`; with the setting off, the V2 `ItemListRequest` is sent directly with no `FilterMessage`; the criterion fails if the sequence ignores the setting or stalls after any step.
- AC-14 (B3): owner `App/GarminSyncIos/Data/GarminFileSyncService.swift` — each downloaded file is parsed, persisted, exported (non-FIT) or exported to HealthKit (best-effort) inline in the transfer-completion callback before the next file is requested; the criterion fails if files wait for a separate batch pass after the queue drains.
- AC-15 (T1): owner `Sources/GarminCore/FileV2TransferHandler.swift` — the first transfer message is skipped when it starts with `00 00 00` and is not buffered into the payload; if it does not start with `00 00 00`, the transfer ends with a failed result and the item is cleared; the criterion fails if the first message is buffered unconditionally or an unexpected first message does not fail the transfer.
- AC-16 (A5): owner new export repository protocol in `App/GarminSyncIos/Domain/Repositories/` + its Data implementation — when a non-FIT file (e.g. GOLF_SCORECARD, KPI, BACKUP_PRIMARY, GPSData) is downloaded, the inflated bytes are written to the export directory at the buildExportPath-equivalent path (typeName directory, year segment, optional timestamp and UUID suffix, content-sniffed extension) and the item is then marked synced; the criterion fails if non-FIT bytes are discarded instead of written.
- AC-17 (B1/FLAG-9): owner new transient-alert use case in `App/GarminSyncIos/Domain/` — when a persist-section failure occurs inside the importer-equivalent step, a transient non-latching user-visible alert is emitted AND the mark-synced request is NOT sent (Android swallows the persist exception with a toast and marks synced anyway — documented deviation FLAG-9 for correct sync state); the criterion fails if the alert latches the pipeline failure state or the mark-synced request is sent on persist failure. (Confirmed deviation.)
- AC-18 (FLAG-1): owner `Sources/GarminCore/FileV2TransferHandler.swift` — when the transfer service closes with zero buffered bytes, no terminal result is produced and the transfer slot stays occupied (the queue stalls until reset); the criterion fails if a failed result clears the slot on a zero-byte close. (Confirmed replication.)
- AC-19 (FLAG-7): owner `App/GarminSyncIos/Data/GarminFileSyncService.swift` — after a transfer completes, the next pull request is sent at the next incoming GFDI packet, not immediately in the completion callback; the criterion fails if the next pull is sent without an intervening GFDI packet. (Confirmed replication.)
- AC-20 (FLAG-5): owner `Sources/GarminCore/FileV2TransferHandler.swift` + `Sources/GarminCore/ZlibInflator.swift` — buffered and inflated transfer data retain the 100 MiB caps (Android's V2 path has no caps — documented deviation FLAG-5 for safety); the criterion fails if the caps are removed or if data beyond the cap is accepted. (Confirmed deviation.)
- AC-21 (FLAG-6): owner `Sources/GarminProtobuf/ProtobufMessageHandler.swift` — a chunk with a misaligned dataOffset or for an unknown requestId never completes reassembly and is dropped without crashing (Android throws `IllegalArgumentException` / NPE — documented deviation FLAG-6 for robustness); the criterion fails if such chunks crash the handler or are merged out of order. (Confirmed deviation.)
- AC-22 (FLAG-2): owner `Sources/GarminProtobuf/ProtobufMessageHandler.swift` — when the advertised maxPacketSize is ≤ 20, `maxChunkSize` becomes ≤ 0 exactly as in Android (whose chunk split then throws); the criterion fails if a > 20 guard is applied. (Confirmed replication.)
