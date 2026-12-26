# Plan

Restructure the four app frameworks into `App/Modules/<Framework>/Source` and `App/Modules/<Framework>/Tests`, create a dedicated unit-test target per framework, repair the pre-existing failures F1-F4 that keep the GarminSyncIos scheme test run red, and resolve the PR #103 merge conflict with origin/main by rebasing the route branch onto origin/main `7e03d1b274fdf7d787f0e194dd8c6482a6c1b3e4` and adopting origin/main's NSLock-based asynchronous `DebugLogRecorder` (dedicated serial file queue) in `Sources/GarminCore/Utils/DebugLogging.swift`, while preserving the iOS-only `Package.swift` declaration. This document is the plan only; the build stage executes the changes. Requirement mapping: R1 Domain, R2 Persistence, R3 Data, R4 Presentation (file moves); R5 dedicated per-framework test targets with dependencies and scheme membership; R6 framework tests kept out of `GarminSyncIosTests`; R7 XcodeGen configuration update plus regeneration without committing generated artifacts; R8 formatting, lint, build, and test validation (all six scheme test targets green plus SPM build/test, executed after the rebase); R9 repair of pre-existing failures F1-F4; R10 conflict resolution and adoption of origin/main's asynchronous NSLock recorder per the user's exact decision "Use origin/main version"; R11 documentation updates.

## Settled user decisions (revision 4 — no user-owned decision remains open)

1. R9 scope: the user answered "Fix failures first" to repairing the pre-existing failures before the pull request. This authorizes repairing F1-F4 in this route. (Unchanged from revision 3.)
2. R10 scope: the user answered "Include SPM fix", so the root SPM package compile error is in scope, not a separate follow-up. (Unchanged from revision 3.)
3. R10 mechanism — SUPERSEDED: revision 3's option (b) (keep the iOS-only `Package.swift` and revert `DebugLogRecorder` to a synchronous NSLock design, reversing the Mutex/Sendable refactor) is replaced. The user's latest exact wording for the PR #103 conflict — "Use origin/main version" — settles the mechanism: adopt origin/main commit `7b7a3fbc85d570d2d100455e04927327f32ff08d`'s NSLock-based asynchronous `DebugLogRecorder` with its dedicated serial file queue, verbatim, and drop the route's synchronous NSLock revert entirely. Restoring `.macOS(.v15)` to the platforms array remains excluded.
4. Conflict scope (verified by merge-tree preview, log `~/.vibe/state/logs/create-test-targets-for-the-frameworks-merge-tree.log`): PR #103 (`300d94b685958396fcdf3a33e16db5bcf9e35c61`) conflicts with origin/main `7e03d1b274fdf7d787f0e194dd8c6482a6c1b3e4` only in `Sources/GarminCore/Utils/DebugLogging.swift`. `App/project.yml` changed on both sides and auto-merges; every other file merges cleanly.

## Current state (verified by read-only inspection of this worktree at `300d94b`)

| Item | Location today | Files |
|---|---|---|
| Domain framework sources | `App/Modules/Domain/Source` (moved from `App/Domain/`) | 95 |
| Persistence framework sources | `App/Modules/Persistence/Source` (moved from `App/Persistence/`) | 39 |
| Data framework sources | `App/Modules/Data/Source` (moved from `App/Data/`) | 20 |
| Presentation framework sources | `App/Modules/Presentation/Source` (incl. `Resources/Localizable.xcstrings`, `Previews/DesignPreviews.swift`) | 95 |
| Domain tests | `App/Modules/Domain/Tests` (moved from `App/GarminSyncIosTests/Domain/`) | 19 |
| Data tests | `App/Modules/Data/Tests` (moved from `App/GarminSyncIosTests/Data/`) | 14 (incl. new `Sync/SleepStageEventPersistenceTests.swift`) |
| Presentation tests | `App/Modules/Presentation/Tests` (moved from `App/GarminSyncIosTests/Presentation/`) | 45 |
| Persistence tests | `App/Modules/Persistence/Tests` (moved from `App/PersistenceTests/`) | 1 |
| App-owned tests | `App/GarminSyncIosTests/WidgetReloadObserverTests.swift` + shared `App/TestSupport/TestSupport.swift` | 2 |
| Widget tests | `App/GarminSyncIosWidgetTests/` (unchanged target) | — |
| Generated mocks | per-framework `Tests/Generated/` dirs (git-ignored, Sourcery) | 3 |

Target inventory in `App/project.yml`: frameworks `Domain`, `Persistence`, `Data`, `Presentation`; app `GarminSyncIos`; extension `GarminSyncIosWidget`; test bundles `GarminSyncIosTests`, `GarminSyncIosWidgetTests`, `PersistenceTests`, `DomainTests`, `DataTests`, `PresentationTests`. The `GarminSyncIos` scheme `testTargets` lists all six test bundles. Module names equal target names, so the moves changed no `import` statement anywhere.

Origin/main advanced from the route base `d348ef5` to `7e03d1b` with four commits: `7b7a3fb` (replace `Synchronization.Mutex` with the NSLock asynchronous recorder in `Sources/GarminCore/Utils/DebugLogging.swift`), `c46eaa1` (embed the Persistence framework in the app target, `App/project.yml`), `756574a` (embed SPM package products in the app target, `App/project.yml`), and merge `7e03d1b`. A full `git diff d348ef5 origin/main` touches only `App/project.yml` and `Sources/GarminCore/Utils/DebugLogging.swift` — origin/main did not modify `Tests/GarminCoreTests/Utils/DebugLogRecorderTests.swift` or `Package.swift` in this range.

Route HEAD `300d94b` currently contains the superseded synchronous NSLock revert in `Sources/GarminCore/Utils/DebugLogging.swift` and a synchronous rewrite of `Tests/GarminCoreTests/Utils/DebugLogRecorderTests.swift`; both are replaced by the conflict resolution below. `Package.swift` is untouched by the route and still declares only `.iOS(.v18)`.

Validation baseline (RunAllTests on the regenerated project, summary `922EBFC4-2DA8-409E-841E-0719B13567E8.txt`): 763 tests, 664 passed, 20 failed, 79 with no result. The 20 failures and 79 no-result entries are pre-existing defects in unchanged code and tests, grouped as F1-F4 below. Separately, at the route base `d348ef5`, `swift build`/`swift test` of the root SPM package failed with "'Mutex' is only available in macOS 15.0 or newer" in `Sources/GarminCore/Utils/DebugLogging.swift`; origin/main commit `7b7a3fb` fixed that exact error by replacing `Mutex` with `NSLock`, which is the version this plan now adopts.

## Decisions for the restructure (R1–R7, approved — unchanged)

1. Target names: `DomainTests`, `DataTests`, `PresentationTests`; the existing `PersistenceTests` keeps its name.
2. Test host: every unit-test bundle depends on target `GarminSyncIos`, which XcodeGen wires as TEST_HOST — the same pattern the existing test targets use.
3. Scheme: `DomainTests`, `DataTests`, `PresentationTests` join the GarminSyncIos scheme `testTargets` alongside the existing three entries.
4. `MyDayStatsTests.swift` is split: its Domain section stays at `App/Modules/Domain/Tests/UseCases/Dashboard/MyDayStatsTests.swift`; its two Data-layer tests move to `App/Modules/Data/Tests/Sync/SleepStageEventPersistenceTests.swift` so `DomainTests` needs no Data/Persistence dependencies.
5. `TestSupport.swift` lives at `App/TestSupport/TestSupport.swift` and is a source of `GarminSyncIosTests`, `DomainTests`, `DataTests`, and `PresentationTests`.
6. Sourcery mocks are generated per test target: `.sourcery-domain.yml`, `.sourcery-data.yml`, `.sourcery-presentation.yml`, each writing to that framework's `Tests/Generated/` (git-ignored); `.sourcery-app.yml` is deleted.
7. `PresentationTests` depends on the `Data` target because `FitImportViewModelTests` uses the Data-layer `GarminSyncFileTypeMapper`.
8. `GarminSyncIosTests` dependencies are trimmed to the `GarminSyncIos` host and the `Domain` target.

## File movement strategy (R1–R4, unchanged)

1. `git mv` each framework: `App/Domain` → `App/Modules/Domain/Source`, `App/Persistence` → `App/Modules/Persistence/Source`, `App/Data` → `App/Modules/Data/Source`, `App/Presentation` → `App/Modules/Presentation/Source` (Presentation's `Resources/Localizable.xcstrings` and `Previews/DesignPreviews.swift` move with `Source`).
2. `git mv` the test trees: `App/GarminSyncIosTests/Domain` → `App/Modules/Domain/Tests`, `App/GarminSyncIosTests/Data` → `App/Modules/Data/Tests`, `App/GarminSyncIosTests/Presentation` → `App/Modules/Presentation/Tests`, `App/PersistenceTests` → `App/Modules/Persistence/Tests`.
3. Split `MyDayStatsTests.swift` per decision 4.
4. `git mv App/GarminSyncIosTests/TestSupport.swift App/TestSupport/TestSupport.swift`.
5. `App/GarminSyncIosTests/` keeps only `WidgetReloadObserverTests.swift`.

No import statement changes anywhere: module names equal target names, which are unchanged.

## XcodeGen configuration changes (R5, R7, unchanged)

| Target | sources | dependencies |
|---|---|---|
| `Domain` | `Modules/Domain/Source` | unchanged (none) |
| `Persistence` | `Modules/Persistence/Source` | unchanged |
| `Data` | `Modules/Data/Source` | unchanged |
| `Presentation` | `Modules/Presentation/Source` | unchanged |
| `DomainTests` (new) | `Modules/Domain/Tests`, `TestSupport/TestSupport.swift` | targets `Domain`, `GarminSyncIos` (TEST_HOST); no packages |
| `DataTests` (new) | `Modules/Data/Tests`, `TestSupport/TestSupport.swift` | targets `Data`, `Domain`, `Persistence`, `GarminSyncIos`; packages `GarminCore`, `GarminEntities`, `GarminProtobuf`, `SQLiteData`, `GRDB`, `StructuredQueriesSQLite` |
| `PresentationTests` (new) | `Modules/Presentation/Tests`, `TestSupport/TestSupport.swift` | targets `Presentation`, `Domain`, `Data`, `GarminSyncIos`; package `GarminCore` |
| `PersistenceTests` (moved) | `Modules/Persistence/Tests` | unchanged: `GarminSyncIos`, `Persistence`, `SQLiteData`, `GRDB`, `StructuredQueriesSQLite` |
| `GarminSyncIosTests` (trimmed) | `GarminSyncIosTests`, `TestSupport/TestSupport.swift` | targets `GarminSyncIos`, `Domain`; no packages |
| `GarminSyncIosWidgetTests` | unchanged | unchanged |
| `GarminSyncIos`, `GarminSyncIosWidget` | unchanged | unchanged |

The GarminSyncIos scheme `testTargets` is `GarminSyncIosTests`, `GarminSyncIosWidgetTests`, `PersistenceTests`, `DomainTests`, `DataTests`, `PresentationTests`. Package dependencies are declared exactly as the corresponding framework targets declare them. After the rebase (see the conflict-resolution section), `App/project.yml` must additionally retain origin/main's app-target embeds from `c46eaa1` (Persistence framework) and `756574a` (SPM package products); the auto-merge result is verified, not assumed.

## Sourcery mock generation, ignore, and lint configuration (R7, unchanged)

1. `.sourcery-domain.yml`: sources `App/Modules/Domain/Source`; output `App/Modules/Domain/Tests/Generated`; testable import `Domain`.
2. `.sourcery-data.yml`: sources `Sources/GarminCore`, `App/Modules/Domain/Source`, `App/Modules/Data/Source`; output `App/Modules/Data/Tests/Generated`.
3. `.sourcery-presentation.yml`: sources `App/Modules/Domain/Source`; output `App/Modules/Presentation/Tests/Generated`; testable import `Domain`.
4. `.gitignore` covers the three `Tests/Generated/` dirs plus the existing `*.xcodeproj` and `App/signing.yml`; `.swiftformat` excludes updated likewise; `.swiftlint.yml` unchanged (generated files carry `swiftlint:disable` headers).

## Pre-existing failure repairs (R9, unchanged)

The user authorized "Fix failures first": repair F1-F4 so the GarminSyncIos scheme test run is green. Repair principles:

1. Diagnose each failure from the RunAllTests records and repair at the owning path named below.
2. Never weaken, skip, or delete a test assertion to reach green; the same observable behavior must be asserted after the repair.
3. Fix test-side defects (mock setup, fixtures, actor isolation, environment pinning) in the test files. Change production code only where a test exposes a genuine production defect, at that production file's owning path, and report every such production change in the build handoff.
4. For F3, pin the environment inside the tests (calendar, timezone, clock injection) instead of depending on the host environment.

| ID | Owning paths | Observed failure (RunAllTests baseline) |
|---|---|---|
| F1 — mock nil-traps | `App/Modules/Domain/Tests/UseCases/Device/DeviceRegistrationUseCaseTests.swift`, `App/Modules/Domain/Tests/UseCases/Sync/SyncPipelineTests.swift`, `App/Modules/Data/Tests/Background/BackgroundSyncManagerTests.swift`, and the generated mocks under `App/Modules/Domain/Tests/Generated/` and `App/Modules/Data/Tests/Generated/` | `DeviceRegistrationUseCaseTests/executeReturnsSnapshotWithStream`, `snapshotStreamReflectsStoreState`, `BackgroundSyncManagerTests/connectionMarksDeviceRegisteredAndDisconnectKeepsPersistedId` crash the test host (crash at `Runner._applyScopingTraits` / nil mock dereference); `SyncPipelineTests/twoPhaseFlowDownloadsAllBeforeImporting` fails its event assertion |
| F2 — main-actor isolation traps | `App/Modules/Presentation/Tests/Charts/StackedStageBarsTests.swift`, `App/Modules/Presentation/Tests/Components/SleepStageStripViewTests.swift` | `StackedStageBarsTests/totalMinutesSumsTheSleptStages` and `SleepStageStripViewTests/hitMappingClampsOutOfRangeFractions` crash the test host at `Runner._applyScopingTraits` instead of producing a result |
| F3 — environment-dependent assertions | `App/Modules/Domain/Tests/UseCases/GraphSeriesTests.swift`, `App/Modules/Domain/Tests/Features/Insights/UseCases/HealthInsightsTests.swift`, `App/Modules/Presentation/Tests/Screens/Dashboard/HeartRateDetailScreenViewModelTests.swift`, `App/Modules/Presentation/Tests/Screens/Scan/ScanScreenViewModelTests.swift`, `App/Modules/Presentation/Tests/Screens/Dashboard/SleepDetailScreenViewModelTests.swift`, `App/Modules/Data/Tests/Sync/DebugDataTests.swift`, `App/GarminSyncIosWidgetTests/ReadinessEquivalenceTests.swift` | 13 tests fail on date/timezone/Bluetooth/environment-dependent expectations (e.g. `GraphSeriesTests/weekRangeQueriesLast7Days`, `HealthInsightsTests/nocturnalHrvFiltersDaytimeSamplesAndAttributesNights` with `+0000`-shifted dates, the four `ScanScreenViewModelTests` bluetooth-state tests, `SleepDetailScreenViewModelTests/stripCaptionShowsStageAndTimeRange`, `DebugDataTests/seededExampleDataProducesInsights`, `ReadinessEquivalenceTests/widgetReadinessMatchesAppReadinessForIdenticalStoreContents`) |
| F4 — test-host crashes, 79 tests with no result | `App/Modules/Presentation/Tests/Screens/Dashboard/StressDetailScreenViewModelTests.swift` (13), `App/Modules/Presentation/Tests/Screens/Settings/SyncSettingsScreenViewModelTests.swift` (16), `App/Modules/Presentation/Tests/Charts/TrendLineChartTests.swift` (14), `App/Modules/Presentation/Tests/Charts/StressBandColorTests.swift` (10), `App/Modules/Presentation/Tests/Theme/VitalPaletteContrastTests.swift` (8), `App/Modules/Presentation/Tests/Theme/VitalMeshGradientTests.swift` (7), `App/Modules/Presentation/Tests/Common/TransientAlertPresentationMapperTests.swift` (3), `App/Modules/Presentation/Tests/Charts/StackedStageBarsTests.swift` (4), `App/Modules/Presentation/Tests/Theme/VitalTypeTests.swift` (2), `App/Modules/Presentation/Tests/Mapping/StressCategoryMapperTests.swift` (1), `App/Modules/Presentation/Tests/Mapping/WeeklySuggestionMapperTests.swift` (1) | The PresentationTests test host crashes mid-run; these 79 tests record "No result" in the RunAllTests summary |

## Conflict resolution and revised R10 (rebase onto origin/main 7e03d1b)

User-settled mechanism: "Use origin/main version". The route branch `route/create-test-targets-for-the-frameworks` must be rebased onto origin/main `7e03d1b274fdf7d787f0e194dd8c6482a6c1b3e4` so PR #103 merges cleanly, and the single conflicting file is resolved by taking origin/main's version verbatim.

1. Rebase: replay the route commit (`300d94b`, originally `54d381c`) onto origin/main `7e03d1b`. The expected and only content conflict is `Sources/GarminCore/Utils/DebugLogging.swift` (per the merge-tree preview log). The rebase itself is an orchestrator-approved git operation; this plan records the required end state, not the mechanics.
2. Resolve `Sources/GarminCore/Utils/DebugLogging.swift` by taking origin/main commit `7b7a3fb`'s version verbatim: `NSLock`-guarded `State` (`enabled`, `directoryOverride`, `pendingLines`, `flushScheduled`), a dedicated serial `fileQueue` (`com.garminsync.debuglog.file`) as the single place file I/O happens, asynchronous `record`/`clear`/flush with rotation, and the `flushForTesting()` / `enqueueOnFileExecutorForTesting()` test hooks. Do not merge the two recorder designs and do not keep any part of the route's synchronous NSLock revert.
3. Restore `Tests/GarminCoreTests/Utils/DebugLogRecorderTests.swift` to origin/main's version. Critical trap: this file does NOT conflict during the rebase — origin/main did not modify it since `d348ef5`, so the route's synchronous rewrite applies one-sided and merges cleanly. It must be explicitly checked out from origin/main, not left as the route's version. The route's synchronous tests assert log-file contents immediately after `record()`/`clear()`, which fails against the asynchronous recorder because `record` defers file I/O to `fileQueue`; origin/main's async tests use the `flushForTesting()` barrier, the `enqueueOnFileExecutorForTesting` gate, a `.serialized` suite, and per-test unique categories for exactly this reason.
4. `Package.swift` is not edited: the platforms array still declares only `.iOS(.v18)` with no `.macOS` entry (excluded by the user's decision).
5. Verify the `App/project.yml` auto-merge: origin/main added the Persistence framework embed (`c46eaa1`) and the SPM package products embed (`756574a`) to the `GarminSyncIos` app target; the rebased file must contain both of those embeds AND the route's `Modules/<Framework>/Source` layout with all six test targets. Regenerate with `make configure` and confirm the generated project builds. If the auto-merge dropped either side's changes, resolve `App/project.yml` to keep both.
6. No other SPM or app file needs changes for the recorder adoption: `App/Modules/Data/Source/DebugLoggingController.swift` and `App/Modules/Data/Source/Repositories/BLEGarminRepository.swift` call only `isEnabled`, `enabledDefaultsKey`, and `record(...)`, whose signatures are unchanged between the two recorder designs; `App/Modules/Data/Tests/DebugLoggingControllerTests.swift` likewise uses only the synchronous `isEnabled` property and needs no adaptation (verified by running `DataTests`).
7. Consequence, not scope: the CI `test-macos` job in `.github/workflows/ci.yml` runs `swift build` and `swift test` on macOS; with origin/main's NSLock recorder (no `Mutex` availability issue) that job can pass again. No CI change is planned.

## Validation (R8, executed by the later build/test-gate/formatter stages, after the rebase)

1. `make configure` regenerates mocks and `App/GarminSyncIos.xcodeproj` from the rebased `App/project.yml`.
2. `swiftformat --lint .` and `swiftlint` exit 0 over the tree.
3. Build and test via the Xcode MCP tools (`mcp_xcode.BuildProject`, `mcp_xcode.RunAllTests`) on scheme GarminSyncIos: all six test targets execute — `GarminSyncIosTests`, `GarminSyncIosWidgetTests`, `PersistenceTests`, `DomainTests`, `DataTests`, `PresentationTests` — with zero failed and zero not-run/no-result tests.
4. `swift build` and `swift test` for the root SPM package exit 0 on the macOS host (validates the adopted origin/main asynchronous NSLock recorder compiles under the iOS-only platform declaration).
5. Post-rebase git state: the route commit sits on top of origin/main `7e03d1b`; PR #103 reports no merge conflict with origin/main; the PR diff contains only this route's changes.
6. `git status` shows no generated artifacts (xcodeproj, `Tests/Generated` dirs, `App/signing.yml`). `Package.resolved` is restored to its committed state (`git checkout -- Package.resolved`) or excluded from the route commit before committing; re-check after the SPM validation runs, which may touch it again.

## Documentation updates (R11)

1. `AGENTS.md`: update the XcodeGen project section — the `App/Modules/<Framework>/Source` layout, the target inventory, and the regeneration trigger paths. Keep the "SPM package notes" section accurate for the adopted recorder: `DebugLogRecorder` guards its state with `NSLock` and performs file I/O on a dedicated serial queue; do not reintroduce platform-gated concurrency primitives (e.g. `Synchronization.Mutex`) there, or `swift build`/`swift test` on macOS break again.
2. `docs/ARCHITECTURE.md`: update the "Test doubles (Sourcery AutoMockable)" section (per-framework configs and git-ignored `Tests/Generated` outputs, described conceptually) and the file/layer organization sections so the layer root reads `Modules/<Layer>/Source`. Do not copy file inventories, symbol names, or config values into `docs/`.
3. `README.md`: re-validate the Building section's statement that `swift build` and `swift test` work on macOS from the command line against the adopted asynchronous NSLock recorder (step 4 of Validation must pass first); describe the concept (package declared iOS-only; recorder synchronized with `NSLock` and a dedicated file queue) without copying config values.

## Out of scope / not applicable

1. Restoring `.macOS(.v15)` to `Package.swift` platforms: explicitly excluded by the user's settled decisions.
2. The synchronous NSLock recorder design from revision 3 (option b): superseded by the user's exact wording "Use origin/main version"; it must not be reintroduced, and the two recorder designs must not be merged.
3. Data and control flow, interfaces, state transitions, error handling of the app: unchanged by the restructure — only file paths move; module and target names are stable. The R9 repairs change test code (and production code only where a test exposes a genuine defect, reported per repair principle 3); the R10 conflict resolution restores origin/main's recorder and test files verbatim.
4. Security and privacy: no new data handling and no secrets; `signing.env` / `App/signing.yml` handling is unchanged.
5. Accessibility: no UI change; Presentation view tests move and are repaired as-is.
6. Migrations and rollback: no data migration; rollback is `git revert` of the route commit (plus re-rebase if origin/main advances again).
7. Compatibility: the iOS 18.0 deployment target and the iOS-only package declaration are unchanged; `GarminSyncIosWidgetTests`' A12 fallback is untouched.

## Assumptions to verify during build (no scope change)

1. After the `MyDayStatsTests` split, `DomainTests` needs no package dependencies; the build confirms this.
2. `FitImportViewModelTests`' `@testable import Data` is load-bearing, so `PresentationTests` keeps a `Data` target dependency; the build confirms no further Data symbols are needed.
3. XcodeGen wires TEST_HOST from the `GarminSyncIos` target dependency exactly as it does for the existing test targets.
4. The F1-F4 root causes confirmed by the builder's diagnosis may require production-side fixes at the owning paths named in the R9 table; every such production change is reported in the build handoff with its requirement ID.
5. `swift build` and `swift test` exit 0 on the macOS host with origin/main's asynchronous NSLock recorder under the iOS-only declaration (origin commit `7b7a3fb`'s stated intent). If SPM refuses a macOS host build, report that as a finding for the orchestrator — do not edit `Package.swift` (the `.macOS` restoration is excluded by the user's decision).
6. The `App/project.yml` auto-merge during the rebase preserves both origin/main's app-target embeds and the route's Modules layout and six test targets; verified after the rebase by inspection plus `make configure` and a build, not assumed.

## Acceptance criteria

- `App/project.yml` Domain target sources point to `Modules/Domain/Source` and all 95 files of the old `App/Domain/` tree exist under it; if any file is missing, the Domain framework target fails to compile with unresolved types.
- `App/Modules/Domain/Tests` contains the 19 files formerly under `App/GarminSyncIosTests/Domain/` (with `MyDayStatsTests.swift` reduced to its Domain section); if a test file is missing, the corresponding Domain test does not run in the GarminSyncIos scheme.
- `App/project.yml` Persistence and PersistenceTests sources point to `Modules/Persistence/Source` and `Modules/Persistence/Tests`; if `PersistenceModelTests.swift` is missing from `Modules/Persistence/Tests`, the PersistenceTests target builds with zero tests and the scheme run silently skips them.
- `App/Modules/Data/Tests/Sync/SleepStageEventPersistenceTests.swift` exists with `persistSleepStoresEachStageEvent` and `repersistDoesNotDuplicateStageEvents`; if those tests remain in a Domain test file, `DomainTests` requires Data/Persistence dependencies visible in `App/project.yml`, inverting the layer direction.
- `App/Modules/Presentation/Source/Resources/Localizable.xcstrings` sits inside the Presentation target sources; if it is left behind, the Presentation target loses its strings catalog and `SWIFT_EMIT_LOC_STRINGS` output breaks.
- `App/project.yml` defines `DomainTests`, `DataTests`, and `PresentationTests` as `bundle.unit-test` targets listed in the GarminSyncIos scheme `testTargets`; if a target is missing from the scheme, `xcodebuild test -scheme GarminSyncIos` (CI job test-ios-app) never executes its tests.
- `App/project.yml` DomainTests dependencies are limited to targets `Domain` and `GarminSyncIos` with no package products; if a Data or Persistence dependency appears there, the layer inversion is visible in the project file.
- `App/GarminSyncIosTests` contains only `WidgetReloadObserverTests.swift` plus the shared `App/TestSupport/TestSupport.swift` source; if any file under `App/GarminSyncIosTests/Data`, `App/GarminSyncIosTests/Domain`, or `App/GarminSyncIosTests/Presentation` remains, framework tests still execute inside the app test target.
- `App/TestSupport/TestSupport.swift` is listed in the sources of `GarminSyncIosTests`, `DomainTests`, `DataTests`, and `PresentationTests`; if it is missing from one of them, tests calling `waitUntil`, `currentValue`, or `TestStreamSource` fail to compile with unresolved identifiers.
- `.sourcery-domain.yml`, `.sourcery-data.yml`, and `.sourcery-presentation.yml` exist and the `Makefile` `mocks` target runs all three; if `make configure` does not regenerate a test target's `Tests/Generated` mocks, that target fails to compile with unknown `...Mock` types.
- `.gitignore` covers `App/Modules/Domain/Tests/Generated/`, `App/Modules/Data/Tests/Generated/`, and `App/Modules/Presentation/Tests/Generated/`; if `git status` lists any generated file (xcodeproj, Generated mocks, `App/signing.yml`), R7 is unmet.
- `swiftformat --lint .` and `swiftlint` exit 0 over the moved tree under `App/Modules`; if either reports a violation in a moved file, R8 is unmet.
- The GarminSyncIos scheme test run over `App/GarminSyncIos.xcodeproj` executes all six test targets (`GarminSyncIosTests`, `GarminSyncIosWidgetTests`, `PersistenceTests`, `DomainTests`, `DataTests`, `PresentationTests`) with zero failed and zero not-run results; if any target reports a failed or no-result test, R8 is unmet.
- `Sources/GarminCore/Utils/DebugLogging.swift` matches origin/main commit `7b7a3fb`'s version: `NSLock`-guarded state, the dedicated `fileQueue`, asynchronous `record`/`clear`, and the `flushForTesting`/`enqueueOnFileExecutorForTesting` test hooks are all present; if the file contains the route's synchronous revert (no `fileQueue`, synchronous writes) or any `Synchronization.Mutex` reference, R10 is unmet.
- `Tests/GarminCoreTests/Utils/DebugLogRecorderTests.swift` matches origin/main's asynchronous version (async tests awaiting `flushForTesting`, the `enqueueOnFileExecutorForTesting` gate test) and passes under `swift test`; if the file uses the route's synchronous style — non-async tests asserting file contents immediately after `record`/`clear` without awaiting the flush — or any test fails, R10 is unmet.
- `Package.swift` platforms array still declares only `.iOS(.v18)` with no `.macOS` entry; if `.macOS(.v15)` or any macOS platform appears in `Package.swift`, R10 is unmet (the user excluded the macOS restoration).
- `swift build` and `swift test` for the root SPM package exit 0 on the macOS host; if either exits non-zero, R10 is unmet.
- The route branch is rebased onto origin/main `7e03d1b274fdf7d787f0e194dd8c6482a6c1b3e4` with the route commit on top, and PR #103 reports no merge conflict with origin/main; if a merge conflict in `Sources/GarminCore/Utils/DebugLogging.swift` (or any file) is still reported, R10 is unmet.
- `App/project.yml` after the rebase contains both origin/main's app-target embeds (the Persistence framework embed from `c46eaa1` and the SPM package products embed from `756574a`) and the route's `Modules/<Framework>/Source` layout with all six test targets; if the auto-merge dropped either origin's embeds or any route test target, R7/R10 is unmet.
- `App/Modules/Domain/Tests/UseCases/Device/DeviceRegistrationUseCaseTests.swift`, `App/Modules/Domain/Tests/UseCases/Sync/SyncPipelineTests.swift`, and `App/Modules/Data/Tests/Background/BackgroundSyncManagerTests.swift` produce pass/fail results with no test-host crash; if any of them crashes (e.g. at `Runner._applyScopingTraits` or on a nil mock), F1/R9 is unmet.
- `App/Modules/Presentation/Tests/Charts/StackedStageBarsTests.swift` and `App/Modules/Presentation/Tests/Components/SleepStageStripViewTests.swift` produce pass/fail results with no test-host crash; if either crashes, F2/R9 is unmet.
- The F3 tests (`GraphSeriesTests/weekRangeQueriesLast7Days` in `App/Modules/Domain/Tests/UseCases/GraphSeriesTests.swift`, `nocturnalHrvFiltersDaytimeSamplesAndAttributesNights` and `recoveryGapFiresAt3SuppressedNights` in `App/Modules/Domain/Tests/Features/Insights/UseCases/HealthInsightsTests.swift`, the bluetooth-state tests in `App/Modules/Presentation/Tests/Screens/Scan/ScanScreenViewModelTests.swift`, `stripCaptionShowsStageAndTimeRange` in `App/Modules/Presentation/Tests/Screens/Dashboard/SleepDetailScreenViewModelTests.swift`, `seededExampleDataProducesInsights` in `App/Modules/Data/Tests/Sync/DebugDataTests.swift`, and `widgetReadinessMatchesAppReadinessForIdenticalStoreContents` in `App/GarminSyncIosWidgetTests/ReadinessEquivalenceTests.swift`) pass deterministically; if any fails with a date, timezone, or Bluetooth-environment-dependent expectation, F3/R9 is unmet.
- Every test listed under F4 in `App/Modules/Presentation/Tests/` (the 79 no-result tests across `StressDetailScreenViewModelTests.swift`, `SyncSettingsScreenViewModelTests.swift`, `TrendLineChartTests.swift`, `StressBandColorTests.swift`, `VitalPaletteContrastTests.swift`, `VitalMeshGradientTests.swift`, `TransientAlertPresentationMapperTests.swift`, `StackedStageBarsTests.swift`, `VitalTypeTests.swift`, `StressCategoryMapperTests.swift`, and `WeeklySuggestionMapperTests.swift`) produces a pass/fail result; if the RunAllTests summary shows any "No result" entry, F4/R9 is unmet.
- No repaired test under `App/Modules/` or `App/GarminSyncIosWidgetTests/` had its assertion weakened, skipped, or deleted to reach green; if any previously failing assertion was removed or inverted, R9 is unmet.
- `Package.resolved` is restored to its committed state or excluded from the route commit after validation; if `git status` shows a modified `Package.resolved` at commit time, the commit is unmet.
