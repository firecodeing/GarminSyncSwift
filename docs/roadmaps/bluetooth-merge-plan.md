# Plan

## Summary

Consolidate the BLEKit SwiftPM library into the GarminCore library: remove the BLEKit library product, the BLEKit target, and the BLEKitTests test target from `Package.swift`; move the six BLEKit source files into a new `Sources/GarminCore/Bluetooth/` subdirectory; move the two BLEKit test files into `Tests/GarminCoreTests/Bluetooth/`; remove same-module `import GarminCore` lines from the moved sources; change the moved tests to `@testable import GarminCore`; update `App/Data/Repositories/BLEGarminRepository.swift` and `App/GarminSyncIosTests/Data/Background/BackgroundSyncManagerTests.swift` to stop importing BLEKit; and remove the BLEKit package-product dependencies from `App/project.yml` while retaining the GarminCore dependency. This is a build-graph and file-location change only — no runtime behavior changes. All other uncommitted work in this worktree (fonts, Presentation refactor, etc.) is preserved untouched; this plan touches only the files named under Owning paths.

## Confirmed decisions (from the user request)

The Bluetooth module is removed as a separate library and integrated into GarminCore. The current `Package.swift` is unchanged and has no Common target; the earlier Common/BLEKit import patch is superseded and is explicitly NOT part of this plan. The consolidation is the smallest coherent one: same files, same code, new module home.

## Changes

### Package.swift

Remove the `.library(name: "BLEKit", targets: ["BLEKit"])` product entry, the `.target(name: "BLEKit", dependencies: ["GarminCore"])` target entry, and the `.testTarget(name: "BLEKitTests", dependencies: ["BLEKit"])` test target entry. The GarminCore target keeps its existing dependencies (SwiftProtobuf, FITSwiftSDK); no new dependencies are needed because the moved sources use only system frameworks (CoreBluetooth, os) and GarminCore symbols that become same-module. After the moves, delete the empty `Sources/BLEKit/` and `Tests/BLEKitTests/` directories (use `git mv` for the files so history is preserved).

### Source move

Move these six files with `git mv` into `Sources/GarminCore/Bluetooth/`: `CBUUIDBridge.swift`, `DiscoveredGarminDevice.swift`, `GarminBLECentral.swift`, `GarminBLECentralDelegate.swift`, `GarminPeripheralConnection.swift`, `GarminPeripheralTransport.swift`. In `GarminBLECentral.swift`, `GarminPeripheralConnection.swift`, and `GarminPeripheralTransport.swift`, remove the now same-module `import GarminCore` lines; keep `@preconcurrency import CoreBluetooth`, `import os`, and all other imports. Keep every `#if canImport(CoreBluetooth)` guard unchanged so GarminCore still builds on platforms without CoreBluetooth. Keep all `public` access levels as-is: App/Data consumes `GarminBLECentral`, `GarminBLECentralDelegate`, `DiscoveredGarminDevice`, and `GarminPeripheralConnection` through the GarminCore module, so they must stay public; `CBUUIDBridge` stays internal; `GarminPeripheralTransport` stays public (smallest diff; its test-used members are also reachable via `@testable import GarminCore`).

### Test move

Move `Tests/BLEKitTests/GarminBLECentralQueueTests.swift` and `Tests/BLEKitTests/GarminPeripheralIsolationTests.swift` with `git mv` into `Tests/GarminCoreTests/Bluetooth/`. In both files, change `@testable import BLEKit` to `@testable import GarminCore`; keep the `#if canImport(CoreBluetooth)` guards and the copyright headers. No test-target changes are needed: `GarminCoreTests` already discovers Swift Testing `@Suite`/`@Test` types and already depends on GarminCore.

### App layer

In `App/Data/Repositories/BLEGarminRepository.swift`, remove `import BLEKit`; the file already imports GarminCore, which now provides `GarminBLECentral`, `GarminBLECentralDelegate`, `DiscoveredGarminDevice`, and `GarminPeripheralConnection`. No other changes. In `App/GarminSyncIosTests/Data/Background/BackgroundSyncManagerTests.swift`, replace `import BLEKit` with `import GarminCore` (it constructs `GarminBLECentral`, which is public, and the GarminSyncIosTests target already depends on the GarminCore package product). In `App/project.yml`, remove the BLEKit package-product dependency entries from both the Data target and the GarminSyncIosTests target while retaining the GarminCore, GarminProtobuf, Persistence, HealthKitExport, and sqlite-data entries, then regenerate the Xcode project with `cd App && xcodegen` (or `make configure`) so the generated `App/GarminSyncIos.xcodeproj` drops its BLEKit references; the generated project is not committed per AGENTS.md.

### Generated and local artifacts (not committed)

The untracked, gitignored `.swiftpm/xcode/xcshareddata/xcschemes/BLEKit.xcscheme` becomes stale once the BLEKit target is removed; delete it locally or let SwiftPM regenerate schemes. The generated `App/GarminSyncIos.xcodeproj` is refreshed by the xcodegen step above. Neither is committed.

### Documentation

Update the one AGENTS.md sentence that lists BLEKit among the Data target's package products so the layer description matches the new graph. Other markdown files (README.md, ROADMAP.md, docs/ARCHITECTURE.md, docs/architecture/ble-transport.md, and previous roadmap plans) also mention BLEKit but were not read under this assignment's constraints; a documentation sweep of those pages is a follow-up, out of scope for this plan.

## Issue analysis

Access control: no breakage. Every type App/Data and the app tests consume from BLEKit is `public` today and stays `public` in GarminCore; internal helpers (`CBUUIDBridge`) remain usable inside the module; test-only members (`GarminBLECentral.delegateQueueKey`, `GarminPeripheralTransport.transmitCBUUID`) are reachable from GarminCoreTests via `@testable import GarminCore`.

Name collisions: verified none. GarminCore today contains no `GarminBLECentral`, `GarminBLECentralDelegate`, `DiscoveredGarminDevice`, `GarminPeripheralConnection`, `GarminPeripheralTransport`, or `CBUUIDBridge` symbol, so the move introduces no redeclaration. GarminCore symbols the BLE sources use (`GarminML`, `CommunicatorV2`, `CommunicatorTransport`, `DiscoveredMLCharacteristics`, `SyncLogger`, `HexEncoding`) resolve same-module after the move.

CoreBluetooth: GarminCore has no CoreBluetooth import today. The moved files keep their `#if canImport(CoreBluetooth)` guards, so the package still builds on non-Apple platforms (the tests compile to nothing there, exactly as they do under BLEKitTests today) and CoreBluetooth auto-links on Apple platforms with no Package.swift framework declaration needed. The `@preconcurrency import CoreBluetooth` annotations and the delegate-queue confinement invariants are unchanged.

Test discovery: `GarminCoreTests` already uses Swift Testing and runs in CI via `swift test` (.github/workflows/ci.yml), so the moved suites are discovered with no configuration change. The compile-time nonisolated contract helpers in `GarminPeripheralIsolationTests.swift` keep working unchanged under `@testable import GarminCore`.

## Validation

Package level (SwiftPM, focused): `swift build` to confirm the package graph builds with no BLEKit target; `swift test --filter GarminBLECentralQueueTests` and `swift test --filter GarminPeripheralIsolationTests` on macOS (where CoreBluetooth exists) to confirm the moved suites pass; the full `swift test` run in CI then covers them as part of GarminCoreTests.

Xcode level (via the MCP bridge, never xcodebuild, per AGENTS.md): after `cd App && xcodegen`, `mcp_xcode.BuildProject` for the GarminSyncIos scheme must succeed and `mcp_xcode.RunSomeTests` must pass the `BackgroundSyncManagerTests` suite.

Known validation constraint (pre-existing, recorded in docs/roadmaps/frontend-design-restart-01.md, NOT fixed by this plan): `mcp_xcode.RunAllTests` on the GarminSyncIosTests scheme fails at link time with a Persistence package-product linker error because the test host does not link the Persistence product that the Data framework depends on. Validation for this change therefore relies on `mcp_xcode.BuildProject` plus `mcp_xcode.RunSomeTests`; the test-gate records the RunAllTests Persistence linker failure as a known failure rather than a regression, and must not silently pass it or fix it out of scope.

Lint: `swiftformat --lint .` and `swiftlint` must exit 0 per AGENTS.md (rules in `.swiftformat` and `.swiftlint.yml`).

## Compatibility

No runtime behavior change: the BLE central, connection, transport, delegate, and repository logic is identical apart from import statements and file location. App targets keep working because the Data and GarminSyncIosTests targets retain their GarminCore package-product dependency. No other consumer of the BLEKit library product exists in this repository (verified by repository-wide grep: only `App/project.yml`, the two App Swift files, `Package.swift`, and the generated project reference it).

## Rollback

Rollback is a single git revert of the consolidation commit. Because all moves use `git mv`, the revert restores the exact prior content: the BLEKit product/target/test-target entries in `Package.swift`, the `Sources/BLEKit/` and `Tests/BLEKitTests/` directories, the BLEKit imports in `BLEGarminRepository.swift` and `BackgroundSyncManagerTests.swift`, and the BLEKit entries in `App/project.yml` (followed by `cd App && xcodegen`). No data migration, schema change, or runtime state is involved; the change is build-graph only.

## Owning paths

Package.swift; Sources/GarminCore/Bluetooth/ (the six moved BLE source files); Tests/GarminCoreTests/Bluetooth/ (the two moved BLE test files); App/Data/Repositories/BLEGarminRepository.swift; App/GarminSyncIosTests/Data/Background/BackgroundSyncManagerTests.swift; App/project.yml; AGENTS.md (one documentation sentence). Validation records follow the route ledger and ~/.vibe/gates rules.

## Acceptance criteria

- `Package.swift` declares no BLEKit library product, BLEKit target, or BLEKitTests test target — unmet when `grep -n BLEKit Package.swift` still matches or `swift build` fails on a BLEKit reference.
- The six BLE source files live under `Sources/GarminCore/Bluetooth/` with no same-module `import GarminCore` left in `GarminBLECentral.swift`, `GarminPeripheralConnection.swift`, or `GarminPeripheralTransport.swift` — unmet when `Sources/BLEKit/` still exists or `grep -rn 'import GarminCore' Sources/GarminCore/Bluetooth/` matches.
- Both BLE test files live under `Tests/GarminCoreTests/Bluetooth/` and import `@testable import GarminCore` — unmet when `Tests/BLEKitTests/` still exists or `grep -rn 'import BLEKit' Tests/` matches.
- `App/Data/Repositories/BLEGarminRepository.swift` and `App/GarminSyncIosTests/Data/Background/BackgroundSyncManagerTests.swift` contain no `import BLEKit` — unmet when `grep -rn 'import BLEKit' App --include='*.swift'` matches.
- `App/project.yml` lists no BLEKit package product in the Data or GarminSyncIosTests targets while retaining the GarminCore product — unmet when `grep -n BLEKit App/project.yml` matches, or when after `cd App && xcodegen` the generated project still links BLEKit or the Data target loses GarminCore and `mcp_xcode.BuildProject` fails.
- `swift test --filter GarminBLECentralQueueTests` and `swift test --filter GarminPeripheralIsolationTests` pass on macOS — unmet when either suite reports a failure or error (the `#if canImport(CoreBluetooth)` guard skipping them on non-Apple platforms is expected, not a failure).
- `mcp_xcode.BuildProject` succeeds for the GarminSyncIos scheme and `mcp_xcode.RunSomeTests` passes `BackgroundSyncManagerTests` — unmet on any build error or red test case in that suite.
- The known Persistence linker blocker is recorded as a known failure rather than a regression: `mcp_xcode.RunAllTests` on the GarminSyncIosTests scheme fails at link time with the Persistence package-product error both before and after this change (recorded per docs/roadmaps/frontend-design-restart-01.md) — unmet when the failure is silently ignored, attributed to this change, or fixed out of scope.
- `swiftformat --lint .` and `swiftlint` exit 0 under the repo rules in `.swiftformat` and `.swiftlint.yml` — unmet when either tool reports an issue in the moved or edited files.
