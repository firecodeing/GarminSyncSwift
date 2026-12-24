# Plan

Per-framework test targets for the `Domain`, `Data`, and `Presentation`
frameworks: their tests move out of the app-hosted `GarminSyncIosTests` bundle
into three new unit-test bundle targets (`DomainTests`, `DataTests`,
`PresentationTests`) that run from the frameworks' own schemes instead of the
app scheme. Scope is the three framework layers only; the `GarminSyncIos`
app target, `GarminSyncIosWidgetTests`, and the SwiftPM package test targets
(`Tests/`) are out of scope except where this plan must not break them.

Base commit: `8cb9bccd10476ffd974a86b4c775a97abc604191`.
User decision D1 (route ledger): restructuring applies to the Data, Domain,
and Presentation targets, from the current branch.

## Owning paths

All acceptance criteria below are owned by one of these paths:

- `App/project.yml` — target and scheme declarations (source of truth; the
  generated `App/GarminSyncIos.xcodeproj` is git-ignored and regenerated).
- `App/DomainTests/`, `App/DataTests/`, `App/PresentationTests/` — moved
  framework test files (new directories).
- `App/GarminSyncIosTests/` — remaining app-only tests.
- `App/TestSupport/` — shared test helpers and generated mocks (new directory).
- `.sourcery-domain.yml`, `.sourcery-data.yml`, `Makefile`, `.gitignore` —
  mock generation wiring.
- `.github/workflows/ci.yml` — CI test schemes.

## Confirmed inventory (verified against the worktree at base commit)

Production targets in `App/project.yml`: `Domain` (framework, no dependencies),
`Data` (framework; depends on `Domain` + package products `GarminCore`,
`GarminProtobuf`, `Persistence`, `HealthKitExport`, `SQLiteData`),
`Presentation` (framework; depends on `Domain` only, strict CA), `GarminSyncIos`
(application; depends on the three frameworks + widget), `GarminSyncIosWidget`
(app extension), plus test bundles `GarminSyncIosTests` and
`GarminSyncIosWidgetTests`. Only the `GarminSyncIos` application target declares
a `scheme` block (testTargets: `GarminSyncIosTests`,
`GarminSyncIosWidgetTests`).

Current test inventory under `App/GarminSyncIosTests/`:

- `Domain/` — 19 test files, all `@testable import Domain`; the only
  cross-layer contamination is `Domain/UseCases/Dashboard/MyDayStatsTests.swift`,
  which also imports `Persistence`, `SQLiteData`, `@testable Data`,
  `@testable GarminCore` because its lower half contains two Data-layer
  integration tests against the real `SyncPersistenceService` +
  `PersistenceDatabase` (`persistSleepStoresEachStageEvent`,
  `repersistDoesNotDuplicateStageEvents`, under a "Data layer (owning test
  files constraint)" MARK).
- `Data/` — 11 test files; imports `@testable Data`, `@testable Domain`,
  `@testable GarminCore` (6 files), `GarminProtobuf`, `Persistence`,
  `SQLiteData`, `BackgroundTasks`, `UIKit`.
- `Presentation/` — 44 test files; imports `@testable Presentation`,
  `@testable Domain` (31 files), `SwiftUI`, `UIKit`; the single exception is
  `Presentation/Screens/Import/FitImportViewModelTests.swift`, which also has
  `@testable import Data` and `@testable import GarminCore` because its test
  `everyTypePickerOptionHasATypedParser` verifies the cross-layer contract
  between `FitImportTypePicker.options` (Presentation),
  `GarminSyncFileTypeMapper.toCore` (Data), and `FitParserRegistry.parse`
  (GarminCore).
- Root: `TestSupport.swift` (shared helpers `waitUntil`, `currentValue`,
  `TestStreamSource`, `StreamCollector`, `startCollecting` — used by tests in
  all three layers and by `WidgetReloadObserverTests`), and
  `WidgetReloadObserverTests.swift` (`@testable import GarminSyncIos`; tests
  the app-target `GarminSyncIos/WidgetReloadObserver.swift`; uses no Data-layer
  types and no generated mocks).

App-only constraints found:

- `Presentation/Common/FieldTypeTests.swift` resolves IBM Plex fonts via
  `UIFont(name:)`; the fonts are bundled through `UIAppFonts` in the **app**
  target's `Info.plist` (`GarminSyncIos/Resources/Info.plist`). It cannot run
  in a hostless test bundle and must stay app-hosted.
- No other test references app resources, entitlements, keychain, or
  `UIApplication`.
- All Presentation tests are logic tests except one:
  `Presentation/Theme/VitalMeshGradientTests.swift` test
  `meshLayerExposesNoAccessibilityElements` instantiates a `UIHostingController`
  (see risk R10 note).
- No test uses `UIHostingController` elsewhere, snapshot testing, or
  `UIApplication`.

Mocks (Sourcery): `.sourcery-app.yml` generates all mocks (from
`Sources/GarminCore`, `App/Domain`, `App/Data`) into the git-ignored
`App/GarminSyncIosTests/Generated/`. The shared template
`Templates/AutoMockable.stencil` unconditionally adds **every** configured
`autoMockableImports` (`GarminCore`, `Combine`, `BackgroundTasks`) and
`autoMockableTestableImports` (`Domain`, `Data`) to **every** generated mock
file. Consequence: any test target compiling that shared Generated dir needs
deps on `Data` and package `GarminCore` — which would silently re-couple
`DomainTests` to the Data layer. Mock usage per layer (verified by grep):

- Domain tests use only Domain-protocol mocks (e.g. `MyDayStatsRepositoryMock`,
  `HealthKitRepositoryMock`, `TransientAlertRepositoryMock`).
- Data tests use Domain mocks + Data mocks (`BackgroundTaskSchedulerProtocolMock`,
  `GarminSyncPersistenceRepositoryMock`) + one GarminCore mock
  (`CommunicatorTransportMock`).
- Presentation tests use only Domain-protocol mocks (use-case and repository
  protocols, e.g. `FitFileImportRepositoryMock`).
- `WidgetReloadObserverTests` and all of `GarminSyncIosWidgetTests` use no
  generated mocks.

No `AutoMockable` protocols exist in `App/Presentation`, and no `App/Domain`
protocol signature references GarminCore/Data/Combine/BackgroundTasks types
(verified by grep; `FitParseResult` lives in `Sources/GarminCore` and is only
referenced by the Data-layer `GarminSyncPersistenceRepository` protocol).

Tool behavior verified with a throwaway `xcodegen` 2.49.1 project in `/tmp`
(no repo changes): XcodeGen generates schemes for **framework** targets and
honors an explicit `scheme: testTargets:` block on them, writing the test
bundle into the scheme's TestAction Testables.

CI (`.github/workflows/ci.yml`, job `test-ios-app`) currently runs only
`xcodebuild test -scheme GarminSyncIos`. After the move, the app scheme no
longer contains the framework tests, so CI must be updated or the framework
tests silently stop running in CI.

## Requirements and acceptance criteria

### R1 — Three framework test-target bundles declared in `App/project.yml`

Add `DomainTests`, `DataTests`, `PresentationTests` as
`type: bundle.unit-test`, `platform: iOS` targets with `GENERATE_INFOPLIST_FILE:
YES` and Debug `SWIFT_ACTIVE_COMPILATION_CONDITIONS: DEBUG`, mirroring the
existing test-target settings.

- AC-R1.1 (App/project.yml): the three targets exist; unmet when
  `grep -n 'DomainTests:\|DataTests:\|PresentationTests:' App/project.yml`
  finds fewer than three target declarations, or when the regenerated project
  (`cd App && xcodegen`) lacks any of them.
- AC-R1.2 (App/project.yml): none of the three targets depends on
  `target: GarminSyncIos` (no TEST_HOST — they are hostless logic tests);
  unmet when any of the three target blocks lists `- target: GarminSyncIos`.
- AC-R1.3 (App/project.yml): dependency sets are exactly — `DomainTests`:
  `target: Domain` only; `DataTests`: `target: Data`, `target: Domain`, packages
  `GarminCore`, `GarminProtobuf`, `Persistence`, `SQLiteData`; `PresentationTests`:
  `target: Presentation`, `target: Domain`, plus the R8 test-only exceptions;
  unmet when a target lists a dependency outside its set.

### R2 — Test files move to the per-framework directories

Move every test file out of `App/GarminSyncIosTests/{Domain,Data,Presentation}/`
into the matching new directory, preserving the internal subpath below the
layer prefix (e.g. `GarminSyncIosTests/Domain/UseCases/Sync/SyncPipelineTests.swift`
→ `App/DomainTests/UseCases/Sync/SyncPipelineTests.swift`). Counts at base
commit: 19 Domain files, 11 Data files, 43 Presentation files (44 minus
`FieldTypeTests.swift`, which stays per R3).

- AC-R2.1 (App/DomainTests/, App/DataTests/, App/PresentationTests/): every
  moved file exists at its new path with unchanged content except the R5 split;
  unmet when `find App/GarminSyncIosTests/Domain App/GarminSyncIosTests/Data
  App/GarminSyncIosTests/Presentation -name '*.swift'` still matches any file
  other than `Presentation/Common/FieldTypeTests.swift`, or when a moved file
  is missing from its new target's sources in the regenerated project.
- AC-R2.2 (App/project.yml): each moved test file is listed in exactly one test
  target's `sources` (the shared `TestSupport/TestSupport.swift` is the only
  file intentionally compiled into multiple targets, per R6); unmet when the
  regenerated `project.pbxproj` shows a moved test file in two test targets or
  in none.

### R3 — App-only tests remain in `GarminSyncIosTests`, which is slimmed

`App/GarminSyncIosTests/` keeps exactly two test files: `WidgetReloadObserverTests.swift`
(tests app-target `WidgetReloadObserver.swift`) and `FieldTypeTests.swift`
(moved from `Presentation/Common/`, app-hosted because it resolves `UIAppFonts`
from the app's `Info.plist`). Its `sources` become the `GarminSyncIosTests`
directory plus `TestSupport/TestSupport.swift`; its dependencies are slimmed to
`target: GarminSyncIos` (keeps TEST_HOST wiring), `target: Domain`,
`target: Presentation`; the package products and the Generated-mocks source are
removed.

- AC-R3.1 (App/GarminSyncIosTests/): the directory contains
  `WidgetReloadObserverTests.swift` and `FieldTypeTests.swift` and no
  `Domain/`, `Data/`, `Presentation/` subdirectories or `Generated/` mocks;
  unmet when any layer subdirectory or `Generated/` remains, or when
  `FieldTypeTests.swift` was moved into `PresentationTests` (its
  `UIFont(name:)` lookups then return nil and every `#require` throws).
- AC-R3.2 (App/project.yml): `GarminSyncIosTests` lists no `package:`
  dependencies and no `TestSupport/Generated` source; unmet when either is
  still present after the edit.

### R4 — Framework schemes carry their test bundles

Add a `scheme:` block with `testTargets` to the `Domain`, `Data`, and
`Presentation` targets in `App/project.yml` (`DomainTests`, `DataTests`,
`PresentationTests` respectively). The `GarminSyncIos` scheme block is
unchanged (`GarminSyncIosTests`, `GarminSyncIosWidgetTests`).

- AC-R4.1 (App/project.yml + generated `App/GarminSyncIos.xcodeproj`):
  after `make configure`, each of `xcshareddata/xcschemes/Domain.xcscheme`,
  `Data.xcscheme`, `Presentation.xcscheme` contains a `TestableReference` to
  its test bundle (`DomainTests.xctest` etc.); unmet when any scheme's
  TestAction lacks the reference (verified by grep on the generated xcscheme
  or via the Xcode MCP scheme inspection).
- AC-R4.2 (generated `GarminSyncIos.xcscheme`): still references
  `GarminSyncIosTests.xctest` and `GarminSyncIosWidgetTests.xctest`; unmet when
  either is missing.

### R5 — `MyDayStatsTests.swift` is split by layer

In `App/DomainTests/UseCases/Dashboard/MyDayStatsTests.swift` keep only the
mock-based `MyDayStats` unit tests (imports reduced to `Foundation`, `Testing`,
`@testable import Domain`). Move the two Data-layer integration tests
(`persistSleepStoresEachStageEvent`, `repersistDoesNotDuplicateStageEvents`)
into `App/DataTests/Sync/SyncPersistenceServiceTests.swift` (the moved file
that already tests the same service), reusing that file's existing `sleepResult()`
fixture helper and deleting the duplicate helper from `MyDayStatsTests.swift`
to avoid a redeclaration.

- AC-R5.1 (App/DomainTests/UseCases/Dashboard/MyDayStatsTests.swift): the file
  imports no `Persistence`/`SQLiteData`/`Data`/`GarminCore` and references no
  `SyncPersistenceService`; unmet when `grep -n 'Persistence\|SQLiteData\|@testable import Data\|@testable import GarminCore\|SyncPersistenceService'
  App/DomainTests/UseCases/Dashboard/MyDayStatsTests.swift` matches.
- AC-R5.2 (App/DataTests/Sync/SyncPersistenceServiceTests.swift): both moved
  test names exist exactly once; unmet when
  `grep -rn 'persistSleepStoresEachStageEvent\|repersistDoesNotDuplicateStageEvents'
  App/DataTests` finds zero or duplicate matches, or when the file defines
  `sleepResult()` twice.

### R6 — Shared test support lives in `App/TestSupport/`

Move `TestSupport.swift` to `App/TestSupport/TestSupport.swift` and list it in
the `sources` of all four app test targets (`DomainTests`, `DataTests`,
`PresentationTests`, `GarminSyncIosTests`).

- AC-R6.1 (App/TestSupport/TestSupport.swift + App/project.yml): the file
exists at the new path and appears in all four targets' sources; unmet when
any of the four target blocks lacks the entry, or when a test using
`waitUntil`/`TestStreamSource` fails to compile in a target missing it.

### R7 — Sourcery mocks are generated per layer

Replace `.sourcery-app.yml` with two configs:

- `.sourcery-domain.yml`: sources `App/Domain`; output
  `App/TestSupport/Generated/Domain`; args `autoMockableImports: []`,
  `autoMockableTestableImports: [Domain]`. Used by `DomainTests`,
  `DataTests`, and `PresentationTests` sources.
- `.sourcery-data.yml`: sources `Sources/GarminCore` and `App/Data`; output
  `App/TestSupport/Generated/Data`; args `autoMockableImports: [GarminCore,
  Combine, BackgroundTasks]`, `autoMockableTestableImports: [Domain, Data]`.
  Used by `DataTests` sources only.

Update the `Makefile` `mocks` target to run `sourcery` (root SPM config,
unchanged), `sourcery --config .sourcery-domain.yml`, and
`sourcery --config .sourcery-data.yml`; update `.gitignore` to ignore
`App/TestSupport/Generated/` instead of `App/GarminSyncIosTests/Generated/`;
delete `.sourcery-app.yml`. `DomainTests` sources include
`TestSupport/Generated/Domain`; `DataTests` sources include both
`TestSupport/Generated/Domain` and `TestSupport/Generated/Data`;
`PresentationTests` sources include `TestSupport/Generated/Domain`;
`GarminSyncIosTests` includes no Generated dir. Each mock class must be
defined in exactly one Generated dir per target (no duplicate-symbol risk:
the two dirs contain disjoint protocol sets).

- AC-R7.1 (.sourcery-domain.yml + App/TestSupport/Generated/Domain): after
  `make mocks`, no file in `Generated/Domain` contains `import GarminCore` or
  `@testable import Data`; unmet when
  `grep -rn 'import GarminCore\|@testable import Data' App/TestSupport/Generated/Domain`
  matches (that would re-couple `DomainTests` to the Data layer).
- AC-R7.2 (.sourcery-data.yml + App/TestSupport/Generated/Data): after
  `make mocks`, `CommunicatorTransportMock` and
  `GarminSyncPersistenceRepositoryMock` exist in `Generated/Data`; unmet when
  either is missing.
- AC-R7.3 (Makefile, .gitignore): `make mocks` regenerates both Generated dirs
  and `.gitignore` ignores `App/TestSupport/Generated/`; unmet when `make
  mocks` still references `.sourcery-app.yml`, when `.sourcery-app.yml` still
  exists, or when `git status --ignored` shows the new Generated dir is not
  ignored.

### R8 — `PresentationTests` carries documented test-only cross-layer deps

`FitImportViewModelTests.swift` (R2 move) verifies a Presentation↔Data↔GarminCore
contract, so `PresentationTests` additionally depends on `target: Data` and
package product `GarminCore`, marked in `App/project.yml` with a comment as
test-only exceptions for that one file. This mirrors the existing precedent
that test targets may depend on multiple layers (`GarminSyncIosWidgetTests`
depends on all three frameworks + packages) while production targets keep
strict CA. No test content changes.

- AC-R8.1 (App/project.yml): the `PresentationTests` block lists `target: Data`
  and package `GarminCore` with the test-only comment; unmet when the comment
  or either dependency is missing, or when `FitImportViewModelTests.swift`
  fails to compile in `PresentationTests` (`cannot find 'GarminSyncFileTypeMapper'`
  / `no such module 'GarminCore'`).

### R9 — CI runs the framework schemes

In `.github/workflows/ci.yml` job `test-ios-app`, extend the Test step to run
`xcodebuild test` for schemes `Domain`, `Data`, and `Presentation` in addition
to `GarminSyncIos` (same project and simulator destination).

- AC-R9.1 (.github/workflows/ci.yml): the Test step invokes all four schemes;
  unmet when the step lists only `-scheme GarminSyncIos` (framework tests would
  silently stop running in CI after R2/R4).

### R10 — Regeneration and validation via Xcode MCP tools

After implementation: `make configure` (mocks + `xcodegen`), then validate
with the Xcode MCP tools only (`mcp_xcode.BuildProject`,
`mcp_xcode.XcodeListRunDestinations`, `mcp_xcode.RunAllTests` /
`mcp_xcode.RunSomeTests`, `mcp_xcode.GetBuildLog`) — never `xcodebuild`
locally — plus `make check` (SwiftFormat/SwiftLint). Run the tests of each of
the four schemes (`Domain`, `Data`, `Presentation`, `GarminSyncIos`) on an iOS
simulator destination and confirm the expected test bundles execute.

- AC-R10.1 (all targets): `mcp_xcode.BuildProject` succeeds; unmet when the
  build log shows a compile or link error in any test target.
- AC-R10.2 (schemes): `mcp_xcode.RunAllTests` on each of the `Domain`, `Data`,
  `Presentation` schemes executes its test bundle with tests actually running
  (non-zero test count, no launch crash); unmet when a scheme reports zero
  tests or the bundle crashes at launch. A previously recorded roadmap finding
  documents a Persistence package-product linker failure when running the
  app-hosted `GarminSyncIosTests` scheme via RunAllTests; the hostless
  `DataTests` bundle (which links `Persistence` directly) and the slimmed
  `GarminSyncIosTests` dependencies may resolve it — if the failure persists
  on the `GarminSyncIos` scheme it must be recorded as a known failure, not
  silently passed and not fixed out of scope.
- AC-R10.3 (App/DomainTests/, App/DataTests/, App/PresentationTests/,
  App/TestSupport/): `make check` reports no new SwiftFormat/SwiftLint
  violations in the moved or new files; unmet when either linter reports an
  issue under those paths.
- Risk note (owner: App/PresentationTests/Theme/VitalMeshGradientTests.swift):
  `meshLayerExposesNoAccessibilityElements` instantiates a `UIHostingController`,
  which may not survive hostless execution. Validation must run this test in
  the `Presentation` scheme; if it crashes without a test host, move just this
  test back to `App/GarminSyncIosTests/` (app-hosted) and record the decision —
  unmet when the test crashes in the hostless run and was not relocated.

## Test move map (exact)

| From (App/GarminSyncIosTests/) | To |
| --- | --- |
| `Domain/**` (19 files) | `App/DomainTests/**` (strip `Domain/` prefix) |
| `Data/**` (11 files) | `App/DataTests/**` (strip `Data/` prefix) |
| `Presentation/**` except `Common/FieldTypeTests.swift` (43 files) | `App/PresentationTests/**` (strip `Presentation/` prefix) |
| `Presentation/Common/FieldTypeTests.swift` | `App/GarminSyncIosTests/FieldTypeTests.swift` (stays app-hosted, R3) |
| `Domain/UseCases/Dashboard/MyDayStatsTests.swift` | split per R5: unit tests → `App/DomainTests/UseCases/Dashboard/MyDayStatsTests.swift`; two integration tests → `App/DataTests/Sync/SyncPersistenceServiceTests.swift` |
| `TestSupport.swift` | `App/TestSupport/TestSupport.swift` (R6) |
| `WidgetReloadObserverTests.swift` | stays at `App/GarminSyncIosTests/WidgetReloadObserverTests.swift` |

## Generated-project implications

- `App/GarminSyncIos.xcodeproj` is generated and git-ignored; after the
  `App/project.yml` edits, regenerate with `make configure` (which also
  regenerates mocks and signing settings). Never hand-edit the generated
  project.
- New shared directories `App/TestSupport/` (helpers + `Generated/Domain`,
  `Generated/Data`) are referenced by target `sources` in `project.yml`;
  XcodeGen accepts both directory and single-file source entries.
- `.gitignore` must ignore `App/TestSupport/Generated/` (replacing the old
  `App/GarminSyncIosTests/Generated/` entry); `App/signing.yml` handling is
  unchanged.

## Decisions vs assumptions

Confirmed by repository evidence (no user input needed):

- `FieldTypeTests` and `WidgetReloadObserverTests` must remain app-hosted
  (UIAppFonts in the app bundle; tests app-target code) — R3.
- The shared-mocks template forces per-layer mock generation, otherwise
  `DomainTests` would inherit a `Data` dependency — R7.
- XcodeGen 2.49.1 supports framework-target schemes with `testTargets` — R4
  (verified experimentally with xcodegen 2.49.1 in /tmp).
- `PresentationTests` may carry test-only cross-layer deps (R8): repo precedent
  is that test targets already depend on multiple layers, and decoupling
  `FitImportViewModelTests` from `GarminSyncFileTypeMapper`/`FitParserRegistry`
  would change what the test verifies. Flagged here so the orchestrator can
  surface it to the user if desired; it does not change production
  dependencies or scope.

Assumptions (validation will confirm or refute):

- Hostless logic tests run all moved tests except possibly
  `VitalMeshGradientTests.meshLayerExposesNoAccessibilityElements` (R10 risk
  note with fallback).
- Slimming `GarminSyncIosTests` to `{GarminSyncIos, Domain, Presentation}`
  compiles (`WidgetReloadObserverTests` uses no Data-layer types — verified by
  grep) and may resolve the previously recorded Persistence linker failure
  (R10.2).
