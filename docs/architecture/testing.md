# Testing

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

## Generated test doubles

Tests must never hand-write test doubles. Protocols that need test doubles
are marked `// sourcery: AutoMockable`, and tests use the mocks that the
generator renders instead of hand-written stubs. Regenerate the mocks with
`make mocks` or `make configure`; the generated files are gitignored and
never committed, and CI installs the generator and produces them before
building and testing. Generated code is excluded from the lint and format
checks.

## Coverage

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

## Test safety

Tests never crash the test process: no `preconditionFailure` or
`fatalError` in test code. Malformed fixtures are reported with
`Issue.record` (or thrown and asserted with `#require`) so a bad fixture
fails the test instead of aborting the run. Force unwraps are allowed only
for compile-time constant UUID fixture strings (`UUID(uuidString:)!`),
disabled folder-wide for `Tests/` via `Tests/.swiftlint.yml` (all other
lint rules still apply there).
