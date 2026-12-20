# Phases

Development roadmap and milestones:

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
