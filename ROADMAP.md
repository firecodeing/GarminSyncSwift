# Roadmap

Migration of the Garmin sync implementation from Gadgetbridge (Android,
Java/Kotlin) to iOS (Swift). See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
for the target architecture. Scope: **communicator v2 only** — every modern
Garmin watch (2018+, including the vívoactive 5) uses the multilink GFDI
service; the v1 legacy communicator and MLR (watch-app installs) are out of
scope for the MVP. "Sync" here means the watch-to-phone data pipeline:
device initialization, file discovery and download (activities, monitoring,
sleep, ECG), FIT parsing of the downloaded files, and persistence of the
parsed samples. Push/control features (notifications, music, alarms,
calendar, watchapps, HTTP proxying) are out of scope.

## Phase 0 — Scaffolding ✅

- [x] Swift package layout with `GarminCore` library
- [x] Dependencies wired: [apple/swift-protobuf](https://github.com/apple/swift-protobuf), [garmin/fit-swift-sdk](https://github.com/garmin/fit-swift-sdk)
- [x] CI (`swift build` / `swift test`)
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
- [x] Protobuf chunked message reassembly (port of
      `ProtocolBufferHandler.ProtobufFragment`): incoming `ProtobufMessage`
      fragments keyed by `requestId` with `dataOffset`/`totalLength`, merged
      until complete — required for paginated `ItemListResponse` and other
      multi-chunk sync responses; outgoing chunking with
      `maxChunkSize = maxPacketSize - 20`
      (implemented in `ProtobufMessage`/`ProtobufMessageHandler`:
      `reassembleProtobuf`, `wrapBytes`)
- [ ] Remaining GFDI messages used in the sync flow (from Gadgetbridge's
      `service/devices/garmin/messages/`): partially done —
      `FileAvailableMessage` and the transfer/status messages
      (`FilterStatusMessage`, `SupportedFileTypesStatusMessage`,
      `DownloadRequestStatusMessage`, `UploadRequestStatusMessage`,
      `CreateFileStatusMessage`, `SetFileFlagsStatusMessage`,
      `FileTransferDataStatusMessage`) are implemented. Still missing:
      `FilterMessage`, `SupportedFileTypesMessage` (request side),
      `CurrentTimeRequestMessage`, `BatteryStatusMessage` (battery is handled
      via the protobuf DeviceStatus service instead), and the streaming
      `FitDefinitionMessage`/`FitDataMessage` (FIT payloads flow via file
      download + the FIT parsers instead)
- [ ] Additional protobuf bindings only where sync needs them:
      `gdi_explore_sync` (historical activity catalog sync) and `gdi_ecg`
      (ECG file reception); add the `.proto` files and regenerate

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
- [x] Keychain storage for pairing secrets — N/A: the GFDI auth handshake
      carries no key material (flag bitfields only) and iOS BLE bonding keys
      are stored by the system automatically; there are no pairing secrets to
      store (verified: no Keychain usage anywhere in the app)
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
- [ ] FileType system (port of `FileType.java`): partially done —
      `GarminFileType` is a full enum (~120 cases) with `dataType`/`subType`
      mapping, a `pull` flag and `typeName` mapping, used by the protobuf
      file sync. Still missing: a `push` flag, and a consumer in the legacy
      directory sync (the sync always starts with the direct V2 file list;
      the legacy sequence is not implemented)
- [x] Supported file types negotiation — superseded: the watch-reply status
      message is parsed, but the request is never sent and the Android
      `completeInitialization` burst is deliberately omitted — with it the
      watch never answers the V2 file list request. There is no legacy sync
      path left to gate; the V2 file-list flow replaced this negotiation
- [ ] Download queue management (port of
      `GarminSupport.processDownloadQueue`): partially done — the V2 queue
      (`pendingPullItems`) processes sequentially with throttled progress
      reporting. Deviations from the Android original: the queue holds
      protobuf `ItemReference`s (no `FileToDownload` type); dedup is done
      watch-side via synced flags (`excludeAllFlags`) instead of a local
      `alreadyDownloaded` check; archive-on-download
      (`SetFileFlagsMessage.ARCHIVE`) is not implemented and there is no
      keep-activity-data-on-device option
- [ ] Pending file processing pipeline: partially done — downloaded files
      are queued and processed asynchronously after the download queue
      drains (`finishDownloadPhaseIfDrained` → `startImportPhase` →
      per-file `processImportFile` in detached tasks). Still missing: ZIP
      handling for ECG and error-report files (non-FIT downloads are
      exported raw and marked synced; the FIT parser registry has no ECG
      case)
- [ ] Sync lifecycle events: partially done — `SystemEventMessage` types
      exist and sync-complete is sent; sync-ready is defined but never
      emitted. Time sync is not implemented (`CurrentTimeRequestMessage`
      is an enum case only; the protobuf `TimeSyncRequest` exists but is
      unused; no time-sync preference). Battery status on sync is done via
      the protobuf DeviceStatus service, but only for phone-button sync —
      watch-button sync deliberately skips it
- [x] RFCOMM fallback file transfer — N/A (platform limitation): some
      devices (e.g. Edge 520 Plus) list no files over BLE and only serve
      them over a Classic Bluetooth RFCOMM link. Not portable to iOS (no
      Classic Bluetooth RFCOMM API) — no `GarminRfcommListener` exists and
      none is planned

## Phase 4 — Persistence

- [x] Persistence layer: the `Persistence` module (`SQLiteData` `@Table`
      structs — `Device`, `ActivitySample`, `Workout`, `SleepSession`,
      `PaiScore`, … — with device relationships and unique
      `deviceId`/PAI date attributes). The schema is defined in
      `PersistenceDatabase.swift` with GRDB's Swift DDL API (38 STRICT
      tables, WAL queue, additive `migrateSchema`); dependencies are
      `sqlite-data`, `GRDB.swift` and `swift-structured-queries`, declared
      in `App/project.yml`. (The earlier SwiftData `@Model` sketch was
      superseded by this SQLiteData/GRDB store.)
- [x] Background sync: `bluetooth-central` background mode +
      `BGTaskScheduler`
- [ ] Extended FIT parsing of synced files (beyond monitoring, from
      Gadgetbridge's `fit/messages/`): partially done via the
      `garmin/fit-swift-sdk` messages — activity records
      (`FitActivityRecord`: heart rate, GPS, power, cadence, temperature),
      workout sessions/laps (`FitWorkoutSession`/`FitWorkoutLap`, persisted
      to `workouts`/`workout_laps`), raw sleep minutes
      (`FitSleepDataRaw` → `raw_sleep_minutes`) and stress with custom
      timestamps are parsed. Still missing: running dynamics (vertical
      oscillation, stance time, vertical ratio) and session start/end
      positions. (`AbstractFit*` generated message classes are N/A — the
      messages come from the fit-swift-sdk dependency)
- [ ] Sample extraction from synced files (port of Gadgetbridge's sample
      providers): partially done — parsed AND persisted: heart rate,
      stress, SpO2, respiration rate, HRV (summary + values), sleep stages,
      restless moments, body energy (body battery), intensity minutes,
      battery level, workout parsing (activity sessions/laps). Still
      missing: naps, solar charge, training load (acute/chronic), ECG data,
      PAI (the `pai_scores` table exists but nothing inserts yet), and
      events (parsed but not persisted)
- [ ] Historical activity catalog sync (`ExploreSyncHandler`, gated by the
      `explore_sync` protobuf binding from Phase 1): walks the watch's
      `LINE_TYPE_ACTIVITY` catalog, fetches each entry as a polyline, and
      exports GPX; re-armed after each file sync

## Phase 5 — App UX

- [x] SwiftUI app shell (iOS 17) with clean architecture
      (`Data`/`Domain`/`Presentation`), Xcode project generated via XcodeGen
      from `App/project.yml`
- [x] Scan screen with view model and unit tests (stubbed use cases and
      repositories)
- [x] Settings screen (connect-automatically and sync-on-connect toggles,
      about/version)
- [x] Dashboard screen: a full health dashboard — greeting + date with a
      sync chip (last-sync timestamp wired to persistence), connection
      warning card, goal gauges (active energy, steps), readiness banner,
      sleep card (duration, deep sleep, score, stage strip), stress card
      (today's average + category), HRV balance card (last-night ms +
      balance gauge against the persisted baseline), body-battery card,
      VO2 max card, and heart-rate / live-metrics entry rows — each linking
      to a detail screen (activity, body battery, heart rate, HRV, sleep,
      stress, readiness). Plus an Insights tab (readiness, recovery, sleep
      trends, training load, intensity) and a home-screen widget
      (readiness + activity gauges over an app-group shared store)
- Pairing relies on iOS BLE bonding — no dedicated pair screen
- [ ] Sync progress and history UI: partially done — download progress
      during sync is wired in Settings → Sync (pipeline stepper, progress
      percentage, per-file status text) and the last-sync timestamp is
      wired to persistence (dashboard sync chip, Settings row,
      `devices.lastSyncDate`). Still missing: a per-file synced/pending
      status list (the Settings screen lists file type names only; a
      "Mark All as Not Synced" action exists but no UI shows which files
      are synced vs pending)

## Phase 6 — Advanced (backlog, pick per need)

All features below are outside the core sync pipeline; pick per need.

### Realtime & external integrations

- [ ] Realtime metrics (heart rate, calories, floors, body battery, steps,
      accelerometer, SpO2, RR intervals) — streaming service callbacks from
      `communicator/v2/Realtime*Callback.kt`, not part of file sync
- [ ] Sleep as Android integration: realtime data streaming consumed by the
      Sleep as Android app, including `SleepAsAndroidSender` action handling
      (start/stop/pause tracking, batch size, alarm vibration via
      find-my-watch)
- [ ] AGPS/EPO download and transfer (via Connect IQ HTTP interceptor)
- [ ] Weather: HTTP interceptor plus FIT encoding
      (`GarminSupport.encodeWeather`: current conditions, hourly ×12, daily
      ×5 as `FitWeatherConditions` local messages)
- [ ] Notification relay (note: iOS can only relay local app notifications;
      degraded vs Android)
- [ ] ECG file reception (`EcgServiceHandler`: transfer start ack, ECG ZIP
      saved to `COMPRESSED/` and queued as a pending file)
- [ ] MLR-based watch app / PRG install (out of MVP scope), including push
      item upload via MLR (`PushItemDataRequest`/`Response` slot reservation,
      control frame, zlib-compressed payload)
- [ ] Connect IQ HTTP handler (`HttpHandler`) with interceptors: AGPS,
      weather, contacts, hydration, image service, OAuth, firewall

### Protobuf service handlers (non-sync services)

Require the corresponding `gdi_*` protobuf bindings (Phase 1). Ports of
`ProtocolBufferHandler` service cases:

- [ ] CoreService location requests (`GetLocationRequest`/`Response`,
      `LocationUpdatedSetEnabledRequest`/`Response` for realtime GPS
      tracking)
- [ ] CalendarEventsService: watch requests calendar events in a time range;
      responds with title, all-day flag, start/end dates (UTC→local
      conversion for all-day events), location, description, organizer
- [ ] SmsNotificationService: canned message lists for SMS responses and
      phone-call dismissal, populated from preferences; `setCannedMessages`
      pushes updates
- [ ] GncsService: `MediaRequest` for notification attachments — fetch,
      scale, JPEG-encode, register via `DataTransferHandler`
- [ ] FindMyWatchService: find-my-phone (`FindMyWatchRequest` with 60s
      timeout, cancel request)
- [ ] RealtimeSettingsService: watch face composition and settings
      requests (`CompositionRequest`/`Response`, `SettingsRequest`/
      `Response`, `SettingsChangeResponse`), startup data with app locale
- [ ] CredentialsService: fake OAuth response for Connect IQ (random
      consumer key/secret, OAuth token/secret), gated by a preference
- [ ] ConnectIqInstalledAppsService: installed app list (UUID, name,
      version, type) and app deletion by store app ID
- [ ] ConnectIqAppSettingsService (`AppConfigHandler`): dynamic app
      configuration get/set
- [ ] DeviceMessageService (`PushNotificationHandler`): CIQ push
      notifications with JSON payload; hydration updates (daily total,
      goal, last entry) and hydration settings
- [ ] DataTransferService: `FileAccessItemRequest`/`Response` for `data_xfer`
      items; OK status triggers push via MLR

### Watchapps & device control

- [ ] GFDI-level notifications (`NotificationsHandler`): notification
      send/delete/update with attributes, call state sync, notification
      attachments, subscription toggle
- [ ] Music control: `MusicControlEntityUpdateMessage` for track info
      (artist, album, title, duration), playback state, phone volume
- [ ] Alarm sync (`GarminSupport.onSetAlarms`): alarms encoded as a FIT file
      (`FitAlarmSettings` + `FitDeviceSettings`) and uploaded
- [ ] Canned messages settings UI (16 slots each for SMS responses and call
      dismissal)
- [ ] Find my phone button (triggers `FindMyWatchService` vibrate)
- [ ] Installed apps browser: list/delete Connect IQ apps on the watch
- [ ] Hydration tracking UI: daily total/goal, last entry, settings
- [ ] Realtime settings browser: watch face composition viewer
- [ ] Loyalty cards watchapp (`GarminLoyaltyCardsApp`): barcode/QR
      generation (ZXing), Catima manager integration
- [ ] Navigation watchapp (`GarminNavigationApp`): turn-by-turn info pushed
      to the watch app (action, instruction, distance, ETA, progress)
- [ ] Watch apps service communicator (`GarminWatchAppCommunicator`):
      Connect IQ watch app messaging over a dedicated BLE service
- [ ] Waypoint sending (`GarminSendWaypointActivity`,
      `WaypointMapController`): send GPS waypoints to the watch with map
      display
- [ ] Workout template encoding (`GarminWorkoutFitEncoder`): encodes a
      `WorkoutTemplate` (steps, targets, exercise titles) into a FIT file
      for upload
- [ ] GPX route conversion (`GpxRouteFileConverter`): GPX to FIT course
      files with turn detection and course points, for upload
