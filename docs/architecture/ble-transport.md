# BLE Transport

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
