# Roadmap

Migration of the Garmin sync implementation from Gadgetbridge (Android,
Java/Kotlin) to iOS (Swift). See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
for the target architecture. Scope: **communicator v2 only** — every modern
Garmin watch (2018+, including the vívoactive 5) uses the multilink GFDI
service; the v1 legacy communicator and MLR (watch-app installs) are out of
scope for the MVP.

## Phase 0 — Scaffolding ✅

- [x] Swift package layout with `GarminCore` library
- [x] Dependencies wired: [apple/swift-protobuf](https://github.com/apple/swift-protobuf), [garmin/fit-swift-sdk](https://github.com/garmin/fit-swift-sdk)
- [x] CI (`swift build` / `swift test` on Linux and macOS)
- [x] AGPL-3.0 license, README, architecture doc

## Phase 1 — Protocol core (offline) ✅

- [x] COBS codec (Garmin framing variant) with golden vectors from
      Gadgetbridge's test suite
- [x] GFDI/FIT CRC-16
- [x] XXTEA (little-endian words, 128-bit key)
- [x] GFDI message layer: 2-byte little-endian length + payload + CRC
      framing, message dispatch (port of `GFDIMessage`, `MessageReader`/`MessageWriter`,
      `DeviceInformationMessage`, `GenericStatusMessage`, `ProtobufMessage`,
      `ProtobufStatusMessage`, `UnhandledMessage`) and the `MessageHandler`
      chain (`MessageHandler` + `MessageHandlerChain`, port of
      `GarminSupport`'s handler list; wired into the app through
      `ProtobufMessageHandler`, the port of `ProtocolBufferHandler`'s
      protobuf slice)
- [x] GDI protobuf bindings: `Protos/garmin/` subset of Gadgetbridge's
      `GBProtobufGenerator` protos (`gdi_core`, `gdi_smart`, `gdi_device_status`,
      `gdi_file_access`, `gdi_data_transfer`, `gdi_data_types`, `gdi_calendar`),
      generated with SwiftProtobuf into `GarminProtobuf` (regenerate via
      `Tools/generate-protobuf.sh`)
- [x] GFDI frame builder/parser tests against captured traffic
      (Instinct 2S device-information packet + phone reply, CRC-verified)

## Phase 2 — BLE + first session

- [x] CoreBluetooth central (`BLEKit`): scan, connect (by device or persisted
      identifier), state restoration (`restoreIdentifier` +
      `willRestoreState`), and reconnect with backoff; feeds `CommunicatorV2`
      via `CommunicatorTransport`. Reconnect backoff ports Gadgetbridge's
      `BtLEQueue` + `AutoConnectIntervalReceiver`: immediate first retry after
      an unexpected disconnect, then exponential 2s doubling capped at 64s,
      reset on connect (`ReconnectPolicy`, unit-tested); bonding/encryption
      failures (`CBError.encryptionTimedOut` and `CBError.connectionTimeout`,
      the port of the GATT force-disconnect status list) stop auto-reconnect;
      watches re-attach automatically when Bluetooth is toggled back on
- [x] Garmin ML GFDI service characteristic pair negotiation
      (`DiscoveredMLCharacteristics`, incl. the single bidirectional
      characteristic fallback, e.g. Forerunner 235)
- [x] Port of `communicator/v2/CommunicatorV2.java`: close-all on start,
      handle management (register/close/close-all, client id 2), GFDI COBS
      callback, chunked ML writes (`maxWriteSize - 1` per packet), unexpected
      GFDI close re-registration, file-transfer service allocation; MLR
      deferred (registrations use `reliable: false`)
- [x] Chunking wired to `maximumWriteValueLength(for:)` (Android requests
      MTU 515; iOS has no MTU request API) — sizing logic ported as
      `MaxWriteChunk` / `CommunicatorV2.updateMaxWriteSize`, wired in
      `GarminPeripheralConnection.didDiscoverCharacteristicsFor`
      (`GarminPeripheralTransport` queues writes and honors
      `canSendWriteWithoutResponse` flow control)
- [x] GFDI negotiation against a real watch (manual smoke test)

## Phase 3 — Auth + file sync

- [x] Pairing/auth negotiation from `GarminSupport.java`: the GFDI-level
      handshake (`AuthNegotiationMessage` 5101 +
      `AuthNegotiationStatusMessage` GUESS_OK/GUESS_KO with the flag bitset).
      Note: the GFDI auth handshake carries no key material — Android relies
      on OS-level BLE bonding for keys
- [ ] Keychain storage for pairing secrets if a future flow negotiates key
      material (the GFDI auth handshake carries no keys; iOS BLE bonding
      keys are stored by the system automatically)
- [x] File transfer: directory listing (legacy GFDI directory download +
      parsing), create-file, chunked download/upload, flags, sync-complete
      (port of `FileTransferHandler` + its message layer)
- [x] FileSyncServiceHandler: protobuf file list (`ItemListRequest`) for the
      new sync protocol — handles the `GDI.Proto.FileAccess.Service` oneof
      (item list/added/pull responses, transfer status, sync button, mark
      synced) with the synced-flag UUID 42405, `gdxmlString` name-map type
      resolution and cursor/transaction pagination (port of
      `FileSyncServiceHandler.kt`); the chunked V2 data transfer after a
      successful `PullItemDataResponse` is a follow-up
- [x] Monitoring FIT download and parsing via the Garmin FIT Swift SDK —
      `FitMonitoringParser` decodes monitoring FIT files and extracts
      monitoring samples (heart rate, calories, steps, distance, cycles,
      active time, ascent/descent, intensity minutes), resting heart rate and
      resting metabolic rate; the port of Android's
      `FitMonitoring.computeTimestamp` resolves `timestamp_16` fields against
      the last full timestamp with 16-bit rollover handling. Verified against
      Gadgetbridge's `TestFitMessageTypeParsing.fit` fixture (monitoring,
      monitoring-info and monitoring-hr-data messages)
- [x] Chunked V2 data transfer — file bytes are fetched over the file-transfer
      service (`FileV2TransferHandler`: request frame `00 00 handleLE16 00 00`,
      compressed payload accumulation and zlib inflate, port of
      `GarminSupport.downloadFileFromServiceV2` + `CompressionUtils.inflate`),
      completing the `FileSyncServiceHandler` transfer-handle follow-up
- [x] Resumable transfers (iOS background BLE windows are unpredictable) —
      `FileTransferHandler.suspendDownload()`/`resumeDownload()` preserve the
      partial fragment across BLE interruptions and re-request the remainder
      with a `DownloadRequestType.continue` request (`crcSeed` = chained CRC
      over the already-received bytes, `dataOffset` = received byte count);
      failed download statuses keep the partial data resumable and
      `discardResumableDownload()` abandons it

## Phase 4 — Persistence + HealthKit

- [x] SwiftData models: device, activity samples, workouts, sleep sessions,
      PAI — the `Persistence` module (`@Model` classes `Device`,
      `ActivitySample`, `Workout`, `SleepSession`, `PaiScore`, with
      device relationships and unique `deviceId`/PAI date attributes);
      sources are `#if canImport(SwiftData)`-guarded and `@available(iOS 17,
      macOS 14, *)`, so the module compiles empty on Linux and older
      deployment targets
- [x] HealthKit export: workouts, heart rate, sleep, steps — the
      `HealthKitExport` module (`HealthKitExporter`, `@unchecked Sendable`,
      iOS-only) converts `Workout`/`ActivitySample`/`SleepSession` data into
      `HKWorkout`/`HKQuantitySample`/`HKCategorySample` via value-parameter
      export methods; wired into the sync flow through
      `SyncPersistenceService` which persists samples to SwiftData and
      exports them to HealthKit after each downloaded monitoring FIT file.
      Sleep data is parsed from `.sleep` FIT files via `FitSleepParser`
      (SleepLevelMesg + EventMesg) into `FitSleepEvent`/`FitSleepSession`
      with proper timestamps, then exported as sleep analysis samples.
- [x] Background sync: `bluetooth-central` background mode +
      `BGTaskScheduler`

## Phase 5 — App UX

- [x] SwiftUI app shell (iOS 17) with clean architecture
      (`Data`/`Domain`/`Presentation`), Xcode project generated via XcodeGen
      from `App/project.yml`
- [x] Scan screen with view model and unit tests (stubbed use cases and
      repositories)
- [x] Settings screen (connect-automatically and sync-on-connect toggles,
      about/version)
- [x] Dashboard screen: device identity, connection state, sync status, and
      discovered file list are wired; the battery and last-sync rows are
      connected to persistence data (battery level via the ported
      `BatteryStatusMessage`/`BatteryStatusHandler`, last sync via the
      `Device.lastSyncDate` attribute)
- Pairing relies on iOS BLE bonding — no dedicated pair screen

## Phase 6 — Advanced (backlog, pick per need)

- [ ] Realtime metrics (heart rate, calories, floors, body battery)
- [ ] AGPS/EPO download and transfer
- [ ] Weather
- [ ] Notification relay (note: iOS can only relay local app notifications;
      degraded vs Android)
- [ ] ECG
- [ ] MLR-based watch app / PRG install (out of MVP scope)
- [ ] Connect IQ HTTP handler
