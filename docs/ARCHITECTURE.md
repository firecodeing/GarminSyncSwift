# Architecture

Port of the Garmin sync implementation from Gadgetbridge (Android, Java/Kotlin)
to iOS (Swift).

## Scope

Only **communicator v2** is ported. Every modern Garmin watch (2018+, including
the vívoactive 5) uses the multilink GFDI service
`6a4e2800-667b-11e3-949a-0800200c9a66`; the v1 legacy communicator is not
needed. MLR (multilink reassembly used for PRG/watch-app installs) is deferred.

## Module layout

| Module | Purpose | Android counterpart |
|---|---|---|
| `GarminCore` | GFDI framing (COBS), CRC-16, XXTEA, message layer, GDI protobuf types | `service/devices/garmin/` (framing + `messages/`) |
| `GarminProtobuf` | SwiftProtobuf-generated GDI messages, subset in `Protos/garmin/`, plus the `FileSyncServiceHandler`/`ProtobufMessageHandler` message handlers | `GBProtobufGenerator/src/main/proto/garmin/*.proto` |
| `FitCodec` (planned) | FIT parse/encode via the official Garmin FIT Swift SDK | `service/devices/garmin/fit/` |
| `GarminDevice` (planned) | Session, auth negotiation, file sync engine (communicator v2 core already in `GarminCore`) | `GarminSupport.java`, `FileTransferHandler` |
| `BLEKit` | CoreBluetooth central + ML transport (scan, connect, state restoration, reconnect backoff) | `service/btle/` |
| `Persistence` | SwiftData models (device, activity samples, workouts, sleep sessions, PAI); HealthKit export planned | GreenDAO schema, `devices/garmin/*SampleProvider` |
| App (planned) | SwiftUI UI, scan/pair/dashboard/settings | Android app UI |

## Dependencies

- **apple/swift-protobuf** — GDI message bindings generated from
  Gadgetbridge's proto files (only the subsets actually used are copied).
- **garmin/fit-swift-sdk** — official Garmin FIT SDK replaces Gadgetbridge's
  custom 6,650-line FIT codec; Gadgetbridge's FIT test files are used as
  golden fixtures.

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

## FIT monitoring parsing (via the Garmin FIT Swift SDK)

Downloaded monitoring FIT files (types 128/28, 128/32, …) are decoded with the
official `FITSwiftSDK` `Decoder` and reduced by `FitMonitoringParser`
(`GarminCore`) into plain sample structs for the later persistence/HealthKit
phase:

- `FitMonitoringSample` — per-`MonitoringMesg` heart rate, calories, steps,
  distance, cycles, active time, ascent/descent and moderate/vigorous
  intensity minutes.
- `FitRestingHeartRateSample` — from `MonitoringHrDataMesg` (all-day and
  current-day resting heart rate); messages without any value are ignored.
- `FitRestingMetabolicRateSample` — from `MonitoringInfoMesg`.
- The FIT spec leaves `timestamp_16` in monitoring messages to be resolved by
  the reader: the port of Android's `FitMonitoring.computeTimestamp` computes
  the sample date from the last full timestamp with signed 16-bit rollover
  handling; messages without any timestamp inherit the previous one.

Unlike Gadgetbridge's custom 6,650-line FIT codec, message decoding itself is
fully delegated to the SDK; the parser only maps the monitoring profile
messages to sample types. The Gadgetbridge `TestFitMessageTypeParsing.fit`
fixture (which exercises monitoring, monitoring-info and monitoring-hr-data)
is shipped under `Tests/GarminCoreTests/Fixtures` and decoded in the test
suite; timestamp rollover is covered with SDK-encoded monitoring files.

## BLEKit (CoreBluetooth transport)

`BLEKit` wraps CoreBluetooth behind the same seams so everything above it stays
testable; all sources are guarded with `#if canImport(CoreBluetooth)` so the
module compiles (empty) on Linux. One public type per file:

- `GarminBLECentral` — `@MainActor` `CBCentralManager` wrapper: scan for the
  Garmin ML service, connect by device or persisted identifier (with
  auto-connect once the identifier shows up in an advertisement),
  `retrieveConnectedPeripherals` for system-connected watches, and state
  restoration via a restore identifier + `willRestoreState` (restored
  peripherals re-run service discovery). Reconnection ports Gadgetbridge's
  `BtLEQueue`/`AutoConnectIntervalReceiver`: immediate retry after an
  unexpected disconnect, then exponential backoff (`ReconnectPolicy`: 2s
  doubling, 64s cap, reset on connect). Unhealthy disconnects stop
  auto-reconnect and drop the watch from the desired-connection roster,
  mirroring the GATT force-disconnect status list (`BtLEQueue.java`):
  `CBError.encryptionTimedOut` (bonding/encryption) and
  `CBError.connectionTimeout` (Android's 0x93). iOS has no equivalents for
  GATT_INTERNAL_ERROR/GATT_ERROR. A desired-connection roster re-attaches
  watches when Bluetooth is toggled off and back on (the port of
  `BluetoothConnectReceiver`); intentional disconnects remove the watch
  from the roster.
- `GarminPeripheralConnection` — per-watch `CBPeripheralDelegate`: discovers
  the ML service, builds `DiscoveredMLCharacteristics` from characteristic
  properties, creates the `CommunicatorV2` instance, sizes writes with
  `maximumWriteValueLength(for:)`, and routes
  `didUpdateValueFor` into `CommunicatorV2.didReceive`.
- `GarminPeripheralTransport` — the `CommunicatorTransport` implementation:
  queued writes honoring `canSendWriteWithoutResponse` flow control
  (`.withoutResponse`) or sequential awaited writes (`.withResponse` fallback
  for single-characteristic peripherals), plus `setNotifyValue` on RX.
- `GarminBLECentralDelegate` / `DiscoveredGarminDevice` — the app-facing
  event protocol and scan/connect value type.

## Persistence (SwiftData)

`Persistence` holds the SwiftData `@Model` classes for the local store (the
counterpart of Gadgetbridge's GreenDAO schema). Like BLEKit, every source is
guarded with `#if canImport(SwiftData)` so the module compiles (empty) on
Linux, and each model is `@available(iOS 17, macOS 14, *)` because the
package still supports macOS 12/iOS 15; one public type per file:

- `Device` — a paired watch (`deviceId` unique, name, product name, firmware
  version, last sync date).
- `ActivitySample` — a monitoring sample (timestamp, heart rate, calories,
  steps, distance, active time) linked to its `Device`.
- `Workout` — title, sport, start/end dates, linked to its `Device`.
- `SleepSession` — start/end dates and deep/light/REM/awake durations.
- `PaiScore` — daily PAI value (`date` unique), linked to its `Device`.

The models are plain storage types for now: mapping from the `FitMonitoring*`
sample structs and the HealthKit export are the follow-up items. Tests use an
in-memory `ModelContainer` for round trips and assert the unique attributes
through `container.schema` (the in-memory store does not enforce unique
constraints on save).

## Phases

1. **Protocol core (offline)** — COBS/CRC/XXTEA + tests ✅ (this scaffold);
   then GFDI message types and generated protobuf bindings.
2. **BLE + first session** — CoreBluetooth transport, `CommunicatorV2` port,
   GFDI negotiation against a real watch.
3. **Auth + file sync** — pairing/key storage (Keychain), file transfer
   handlers, monitoring FIT download.
4. **Persistence + HealthKit** — SwiftData samples, HealthKit export,
   background sync (`bluetooth-central` mode, `BGTaskScheduler`).
5. **App UX** — scan/pair/dashboard/settings.
6. **Advanced (backlog)** — realtime metrics, AGPS, weather, notifications
   (note: iOS relay limits), watch app install (MLR), Connect IQ HTTP.

## App architecture (clean architecture)

The iOS app follows clean architecture with three layers:

- **Presentation** — SwiftUI views and view models. View models depend only
  on use cases, never on repositories directly.
- **Domain** — use cases and repository protocols. Pure business logic, no
  framework dependencies.
- **Data** — repository and service implementations.

### Use case principles

Each use case follows the **single responsibility principle**:

- **Does one thing.** A use case performs exactly one action or query.
- **Only `execute()`.** A use case exposes a single public method
  `execute()`. It may take parameters and return a value (optionally
  `async throws`). It has no other public methods or stored properties.
- **Can compose other use cases.** A use case may inject other use cases
  as dependencies, enabling composition (e.g., a `SyncDevice` use case
  that composes `ConnectGarminDevice` and `RequestGarminFileList`).

Two kinds of use cases exist:

| Kind | Interface | Example |
|---|---|---|
| **Action** | `execute(...)` — may take parameters, may be `async throws` | `StartScanning`, `ConnectGarminDevice`, `RequestGarminFileList` |
| **Query** | `execute() -> State` — returns a struct of publishers | `ScanStateUseCase`, `DashboardStateUseCase` |

Action use cases take their dependencies (repository, parameters) via
`init` or `execute()`; `execute()` performs the action. Query use cases
return a state struct whose publishers the View model subscribes to —
they do not perform actions but provide state.

## Localization

All user-facing strings in the app must be translatable. This is a hard
requirement — no hardcoded strings in views, view models, or anywhere in
the presentation layer.

### Rules

- **Use `String(localized:)`** for all user-facing text in SwiftUI views.
  Never use raw string literals for UI text.
- **Use `NSLocalizedString`** for strings needed outside of SwiftUI's
  localization system (e.g., `String(format:)` calls, error messages
  passed to alerts).
- **String Catalog** (`.xcstrings`) is the source of truth for
  translations. Strings are extracted automatically at build time when
  `SWIFT_EMIT_LOC_STRINGS` is enabled (already set in `project.yml`).
- **No string concatenation** for localized text. Use `String(format:)`
  with format specifiers instead of building strings by appending
  variables.
- **Pluralization** must use `String(localized:)` with proper plural
  rules (e.g., `"%d file(s)"` should use `.stringsdict` or String
  Catalog plural rules).

### Examples

```swift
// Correct — localized
Text("Sync")
Text(String(localized: "Requesting file list…"))
Text(String(format: NSLocalizedString("%d%% complete", comment: ""), value))

// Wrong — hardcoded
Text("Sync Now")
Text("Requesting file list...")
Text("\(value)% complete")
```

### String Catalog

The app uses Xcode's String Catalog (`.xcstrings`) for managing
translations. The catalog is generated automatically from source code
annotations. To add a new language:

1. Open the `.xcstrings` file in Xcode
2. Add the target language
3. Provide translations for each string

The String Catalog handles pluralization, gender, and other locale-specific
rules automatically.

## Testing

Unit tests use [Swift Testing](https://github.com/swiftlang/swift-testing)
(`import Testing`, `@Suite`/`@Test`, `#expect`), which is built into the
Swift 6 toolchain and runs natively under `swift test` on both Linux and
macOS; parameterized `@Test(arguments:)` is used for data-driven vectors.

**Never add test-only code (methods, properties, `#if DEBUG` blocks) to
production source files.** Test scaffolding belongs in the test target —
use protocols with mock implementations, dependency injection, or
simulate the full flow (e.g., send handle-management responses through
the communicator's `didReceive`) instead of adding test hooks to
production types.

- Golden vectors from Gadgetbridge's test suite
  (`app/src/test/java/.../garmin/`) are ported to Swift tests.
- BLE behavior is behind a transport protocol so the session engine runs
  against scripted peripherals in unit tests; real-device smoke tests are a
  manual release gate.
- The communicator v2 state machine is tested against a scripted
  `CommunicatorTransport`: registration flows, chunked sends, COBS round
  trips, and re-registration edge cases.
- The reconnect backoff (`ReconnectPolicy`) is unit-tested (immediate first
  retry, exponential doubling, 64s cap, reset); live CoreBluetooth behavior is
  a manual smoke test against a real watch.
- The GFDI auth negotiation tests cover the GUESS_OK status reply round trip,
  GUESS_KO status parsing, and unknown status codes falling back to
  `UnhandledMessage`.
- The file-transfer tests cover byte-exact wire formats for all transfer
  messages, parser round trips through `GFDIParser`, and the
  `FileTransferHandler` state machine against scripted messages: directory
  listing with pull/unknown-file filtering, chunked downloads with CRC and
  offset validation, the full upload flow to sync-complete, upload queuing,
  and failure paths.
- The V2 data-transfer tests cover the request frame written on service
  connect, chunked accumulation with zlib inflate to completion, failed
  inflation, empty transfers, service exhaustion, and the communicator-level
  close routing.
- The resume tests cover suspend/resume round trips with chained CRC
  continuation, the `DownloadRequestType.continue` request fields, repeated
  and conflicting download-status replies after a resume, failed-status
  retention of partial data, and discarding the resumable fragment.
- The FIT monitoring parser is verified against Gadgetbridge's
  `TestFitMessageTypeParsing.fit` fixture and SDK-encoded monitoring files
  (`timestamp_16` resolution, rollover handling, timestamp inheritance, and
  resting-heart-rate filtering).
- The file-sync service tests cover `ItemListRequest` flag/cursor/transaction
  building, the item-list name map and pull/unknown-file filtering with type
  name rewriting, pagination continuation replies, pull-response success and
  failure paths, the transfer-status reply, the sync-button flag, and
  `markSynced` behavior with and without `fetchUnknownFiles`.
- The persistence tests cover `Device`/`ActivitySample`/`Workout`/
  `SleepSession`/`PaiScore` round trips through an in-memory `ModelContainer`,
  device relationships, and the unique `deviceId`/PAI-date attributes via the
  container schema; they are compiled out where SwiftData is unavailable.
- Tests never crash the test process: no `preconditionFailure` or
  `fatalError` in test code. Malformed fixtures are reported with
  `Issue.record` (or thrown and asserted with `#require`) so a bad fixture
  fails the test instead of aborting the run. Force unwraps are allowed only
  for compile-time constant UUID fixture strings (`UUID(uuidString:)!`),
  disabled folder-wide for `Tests/` via `Tests/.swiftlint.yml` (all other
  lint rules still apply there).
