# garmin_sync_ios

Garmin device sync for iOS — a Swift port of the Garmin implementation from
[Gadgetbridge](https://codeberg.org/Freeyourgadget/Gadgetbridge) (AGPL-3.0).

The goal is a native iOS app that talks to Garmin watches over BLE using the
GFDI protocol (communicator v2), syncs monitoring FIT files, and exports
health data to HealthKit.

## Status

Early scaffold. Phase 1 (protocol core) is in progress:

- [x] COBS codec (Garmin framing variant) — `Sources/GarminCore/CobsCoDec.swift`
- [x] GFDI/FIT CRC-16 — `Sources/GarminCore/ChecksumCalculator.swift`
- [x] XXTEA (little-endian words, 128-bit key) — `Sources/GarminCore/Xxtea.swift`
- [ ] GFDI message layer + GDI protobuf messages (SwiftProtobuf)
- [ ] Communicator v2 session (BLE, CoreBluetooth)
- [ ] Pairing/auth, file sync, FIT parsing (Garmin FIT Swift SDK)
- [ ] Persistence + HealthKit export
- [ ] App UI

See [ROADMAP.md](ROADMAP.md) for the migration roadmap and
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the target architecture.

## Dependencies

- [apple/swift-protobuf](https://github.com/apple/swift-protobuf) — GDI
  protobuf message bindings generated from Gadgetbridge's `.proto` files
- [garmin/fit-swift-sdk](https://github.com/garmin/fit-swift-sdk) — official
  Garmin FIT SDK for Swift, used for FIT file parsing/encoding

## Building

Open `Package.swift` in Xcode (File → Open…), or from the command line:

```sh
swift build
swift test
```

The package core is pure Swift (Foundation only), so it builds and tests on
macOS and Linux. The app and CoreBluetooth layers are added in later phases.

## Code style

The codebase is formatted with
[SwiftFormat](https://github.com/nicklockwood/SwiftFormat) and linted with
[SwiftLint](https://github.com/realm/SwiftLint). Configuration lives in
`.swiftformat` and `.swiftlint.yml`, and CI enforces both. To check locally:

```sh
brew install swiftformat swiftlint
swiftformat --lint .
swiftlint
```

## License

AGPL-3.0 — see [LICENSE](LICENSE). The protocol code is ported from
Gadgetbridge, copyright its contributors.
