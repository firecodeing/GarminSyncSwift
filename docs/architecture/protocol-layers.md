# Protocol Layers

Bottom-up description of the Garmin protocol stack, from BLE transport to
the session/sync engine.

## Protocol layers (bottom-up)

1. **BLE transport** — Garmin ML GFDI service with RX characteristic pairs
   `6a4e2810…2814` / TX `6a4e2820…2824`. One pair is negotiated per
   connection. MTU is requested up to 515 on Android; on iOS use
   `maximumWriteValueLength(for:)` to size chunks.
2. **COBS framing** — Garmin variant with leading and trailing `0x00`
   delimiters; frames are self-delimiting and the decoder must recover from
   lost BLE notifications (implemented in `CobsCoDec`).
3. **GFDI messages** — 2-byte little-endian length, payload, 2-byte CRC-16
   (`ChecksumCalculator`); messages are dispatched by type in `GFDIParser`
   (port of `GFDIMessage.parseIncoming`), with reader/writer primitives in
   `MessageReader`/`MessageWriter`. Incoming messages are offered to a chain
   of `MessageHandler`s (`MessageHandlerChain`, the port of `GarminSupport`'s
   handler list); the first non-nil follow-up message is sent back after the
   ack. The protobuf slice of that chain is `ProtobufMessageHandler` (port of
   `ProtocolBufferHandler`), which reassembles chunked `Smart` payloads and
   elaborates file-access services through `FileSyncServiceHandler`.
4. **Encryption** — XXTEA (`Xxtea`) applied during auth negotiation and for
   selected message flows.
5. **Auth negotiation** — `AuthNegotiationMessage` (5101) and
   `AuthNegotiationStatusMessage` (GUESS_OK/GUESS_KO with the flag bitset),
   the port of `AuthNegotiationMessage.java`/`AuthNegotiationStatusMessage.java`;
   no key material is exchanged on GFDI — pairing keys come from OS-level
   BLE bonding.
6. **GDI protobuf** — higher-level device messages wrapped in `ProtobufMessage`
   (type 5043/5044, chunked via `ProtobufStatusMessage`); the service subset
   Gadgetbridge handles lives in `Protos/garmin/` and is generated into
   `GarminProtobuf` (regenerate with `Tools/generate-protobuf.sh`).
7. **Session/sync engine** — onboarding, auth, file directory listing,
   create-file, download, flags, monitoring FIT ingestion.

## Communicator v2 (port of `CommunicatorV2.java`)

The multilink handle-management state machine lives in `GarminCore`, decoupled
from CoreBluetooth so it runs in unit tests against a scripted transport:

- `CommunicatorTransport` — the transport seam (`write`,
  `enableNotifications`); the future CoreBluetooth central implements it and
  forwards characteristic updates into `CommunicatorV2.didReceive`.
- `GarminML` / `DiscoveredMLCharacteristics` — ML service and
  characteristic UUIDs (`6a4e2800`, RX `6a4e2810…2814`, TX
  `6a4e2820…2824`), RX/TX pair negotiation with the single
  bidirectional-characteristic fallback used by e.g. the Forerunner 235.
- `HandleManagementMessage` / `HandleManagementResponse` — the 13-byte
  handle-0 control packets (register/close/close-all, client id 2,
  little-endian) and their parsing.
- `CommunicatorV2` — the state machine: close-all on start, GFDI
  registration feeding a COBS decode callback, chunked ML writes
  (`maxWriteSize - 1` data bytes per packet, handle byte prefix), unexpected
  GFDI close re-registration, and file-transfer service allocation via
  `startTransfer`.

MLR (reliable multilink, ack/retry reassembly for watch-app installs) is
deferred; all registrations use `reliable: false`.

## Realtime metric services

Alongside file transfer, the ML service supports on-demand realtime metric
streams: the watch pushes live samples (heart rate, steps, calories, floors,
body battery) to a client that has registered the matching services.
Registration is per client — the watch streams to registered clients and
stops when the service is closed. This is distinct from file sync: file sync
pulls stored files (activities, monitoring FIT data) off the watch, while
realtime streams are live, ephemeral values with no file behind them.

The app registers these streams only inside a user-started live session: a
Start button on the dashboard registers the metric services and opens a live
screen, and Stop, watch disconnect, or app backgrounding closes them again
(the watch can also end a session by closing a service). There is no
continuous background streaming. Live samples are display-only — synced
monitoring files already persist heart rate, steps, and calories through file
sync, so storing every live sample would duplicate that data. The watch
chooses the streaming rate; the UI shows only the latest value per metric.

## File transfer (port of `FileTransferHandler.java`)

The GFDI file-transfer message layer and the transfer state machine live in
`GarminCore`, modeled like Android's `MessageHandler` chain: incoming parsed
messages are fed to `FileTransferHandler.handle(_:)`, which returns the
outgoing reply messages (a single return value in Android becomes an array
here, since a completed upload step can emit both the next queued
`CreateFileMessage` and the `SystemEventMessage` sync-complete).

- `GarminFileType` — the full numeric data-type/sub-type table from
  `FileType.java` (FIT files are 128/x, device XML 8/255, misc 255/x), with
  the `pull` flag that decides which directory entries are fetched.
- `DirectoryEntry` — the 16-byte wire entry (index, type/sub-type, number,
  flags, size, timestamp with the watch's zero-`no date` sentinel) shared by
  the directory listing parser and `FileAvailableMessage`.
- `GarminTimeUtils` — Garmin epoch (631065600) conversions; wire timestamp 0
  surfaces as `nil` date.
- Download side: `DownloadRequestMessage`/`DownloadRequestStatusMessage`,
  `FileTransferDataMessage`/`FileTransferDataStatusMessage` (chunk offsets
  and chained CRC-16 over payloads, verified per chunk), and directory
  downloads that fan out into `pendingDownloads` per the `pull`/`fetchUnknown
  Files` rules; completed files surface as `FileDownloadedEvent`s.
- Resumable downloads (iOS-specific, built on the `DownloadRequestType
  .continue` request the wire protocol already defines): iOS background BLE
  windows can end mid-transfer, so `FileTransferHandler.suspendDownload()`
  parks the partial fragment and `resumeDownload()` re-requests the remainder
  with `crcSeed` = the chained CRC of the already-received bytes and
  `dataOffset` = the received byte count — the watch continues from there
  instead of restarting. A failed download status keeps the partial data
  resumable (the failure event still fires); `discardResumableDownload()`
  abandons it. After a resume, a repeated download-status reply with the same
  size is accepted (the size was already set).
- Upload side: `CreateFileMessage`/`CreateFileStatusMessage`,
  `UploadRequestMessage`/`UploadRequestStatusMessage`, chunked
  `FileTransferDataMessage` writes capped at `maxPacketSize - 13` payload
  bytes (default 375), and the `SystemEventMessage` SYNC_COMPLETE once the
  watch confirms the final offset; concurrent uploads queue until the
  current one finishes.
- `SetFileFlagsMessage`/`SetFileFlagsStatusMessage` (archive/erase/read/
  write bitset), `FileAvailableMessage`, `SynchronizationMessage`
  (bitmask-based should-proceed gate), and `SystemEventMessage`.
- Parser wiring: response statuses dispatch by original message id
  (falling back to `GenericStatusMessage` for short/non-ack bodies, matching
  Android's `GFDIStatusMessage` dispatch), and the file messages
  (`fileTransferData`, `fileAvailable`, `createFile`, `synchronization`)
  parse as first-class messages.

The legacy GFDI directory flow above is the working path today; the protobuf
file list below is the new sync protocol layer.

## File sync service (port of `FileSyncServiceHandler.kt`)

`FileSyncServiceHandler` lives in `GarminProtobuf` because it speaks raw
generated GDI messages and reuses `GarminFileType` (extended with the
`name`/`typeName` tables and `findByTypeName` from `FileType.java`) from
`GarminCore`. It handles the `GDI.Proto.FileAccess.Service` oneof:

- `ItemListRequest` building — excludes (and requests) the synced flag
  `42405/42405`, resumes via `sessionID` (cursor pagination within a listing)
  or `transactionID` (next page), so watches with more than ~100 items are
  fully walked.
- `ItemListResponse` — resolves item type names via the `gdxmlString`/`gdxml
  StringKey` name map (only the first entry of a type carries the string),
  queues `PullItemDataRequest`s for pullable files per the `fetchUnknown
  Files` rule, rewrites the item's `dataType.gdxmlString` to the resolved
  canonical name (with the `DEVICE_XML` special case for string key 3 and the
  `TYPE_<key>` fallback), and continues cursor pagination immediately by
  returning the next list request as a reply.
- `ItemAddedNotification` — queues pullable files pushed by the watch.
- `PullItemDataResponse` — success records the `transferHandle` for the
  follow-up chunked V2 data transfer (deliberately deferred); failure
  surfaces as a `FileV2DownloadedEvent(success: false)`.
- `TransferStatusRequest` — replied with `TransferStatusResponse`
  (`nextTransferPriority = 1`); `SyncButtonNotification` flags a full sync;
  modify-flags/item-updated/resource-update notifications need no reply.
- `markSynced(_:)` — builds the `ModifyFlagsRequest` setting the synced flag;
  when `fetchUnknownFiles` is on it is skipped for unknown or non-pullable
  types (settings/courses/locations must not be marked synced).

The actual file bytes arrive through the chunked V2 data transfer (port of
`GarminSupport.downloadFileFromServiceV2`): `FileV2TransferHandler`
(`GarminCore`) allocates a file-transfer service via
`CommunicatorV2.startTransfer`, writes the 6-byte request frame
`00 00 handleLE16 00 00` on connect, accumulates the compressed chunks the
watch streams back, and on service close inflates them with `ZlibInflator`
(Apple's Compression framework raw-DEFLATE after the 2-byte zlib header,
matching Gadgetbridge's `CompressionUtils.inflate`/`java.util.zip.Inflater`)
into a `FileV2DownloadedData` result. Failed inflation surfaces as
`success: false`; exhausting the six file-transfer services signals close
without starting. The inflator is Apple-only; on Linux it is a stub, so the
transfer-handler tests that need real inflation are compiled out there.
