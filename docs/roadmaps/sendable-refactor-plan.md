# Plan

*Sendable refactor route `sendable-refactor-001`, planned against base commit
9dcbfdc. Scope settled in interview (this task); technical feasibility of the
FileManager wrapper verified by compile and runtime tests on Swift 6.4.4
(swiftlang-6.4.4.3.6, `-swift-version 6`) — see Verified facts.*

## Goal

Resolve the seven `Removal plan:` TODO comments that describe dropping
`@unchecked Sendable` annotations, per the user's confirmed decisions:

1. **FileExportDirectoryStore** — introduce a `Sendable` `FileManager` wrapper
   (a `final` subclass declaring `@unchecked Sendable` conformance — checked
   conformance does not compile at point of use because `NSFileManager` is
   `@_nonSendable(_assumed)` in the SDK), inject it into the store, drop the
   store's own `@unchecked Sendable` annotation (checked `Sendable` instead),
   and remove the "Removal plan" comment.
2. **BackgroundSyncManager** — remove only the "Removal plan" sentence from the
   `BackgroundTaskHandle` doc comment; keep the `@unchecked Sendable` annotation
   and the rest of the safety-invariant documentation unchanged.
3. **Out of scope (user-confirmed "keep as-is")** — the five remaining
   "Removal plan" comments and their `@unchecked Sendable` annotations in
   `BLEGarminRepository.swift` (2), `LiveMetricsService.swift` (1), and
   `GarminFileSyncService.swift` (2) stay exactly as they are.

## Confirmed decisions (interview, this task)

| ID | Decision |
| --- | --- |
| Q1 | The two Apple-framework items are permanent designs, not pending TODOs: `BGTask`/`BGAppRefreshTask` and `FileManager` are Objective-C framework types that will never gain `Sendable` conformance from Apple. For `BackgroundTaskHandle`, remove the misleading "Removal plan" sentence and keep `@unchecked Sendable` with its documented queue-confinement invariant. |
| Q2 | For `FileExportDirectoryStore`, create a `Sendable` `FileManager` wrapper class and inject it, so the store's `@unchecked Sendable` annotation can be dropped. User's rationale: `FileManager` is not `final`, so a `final` subclass can declare the conformance itself. **Revision (post-review):** the wrapper must declare `@unchecked Sendable` because `NSFileManager` is `@_nonSendable(_assumed)` in the SDK — checked conformance fails at point of use. User approved this correction; the store still drops its own `@unchecked`.
| Q3 | `BackgroundTaskHandle`: skip the refactor — remove the "Removal plan" comment, keep `@unchecked Sendable` as-is (no actor conversion). |
| Q4 | `BLEGarminRepository`, `LiveMetricsService`, `GarminFileSyncService`: keep exactly as-is — comments and `@unchecked` annotations unchanged. |

## Verified facts

Compile and runtime tests executed on the build machine (Swift 6.4.4,
`-swift-version 6`, macOS):

- `final class X: FileManager, Sendable {}` typechecks in isolation but the
  checked conformance **fails at point of use** — `NSFileManager` is annotated
  `@_nonSendable(_assumed)` in the Xcode 27.3 SDKs, so storing the wrapper in
  a checked-`Sendable` class is rejected by the compiler. The wrapper must
  declare `@unchecked Sendable`; the store can then declare checked `Sendable`
  over it (verified to compile).
- A composition wrapper storing a `FileManager` property **cannot** be checked
  `Sendable` (compiler error: "stored property 'inner' of 'Sendable'-conforming
  class has non-Sendable type 'FileManager'") — so subclassing, not
  composition, is the correct wrapper shape.
- A subclass instance `SendableFileManager()` instantiates and correctly
  performs every `FileManager` operation `FileExportDirectoryStore` uses:
  `createDirectory(at:withIntermediateDirectories:)`,
  `setAttributes(_:ofItemAtPath:)`, `urls(for:in:)`, `removeItem(at:)`; file
  writes via `Data.write(to:)` are unaffected.
- The Domain protocols `GarminDeviceRepository`, `LiveMetricsRepository`,
  `GarminFileSyncRepository`, and `GarminFileExportRepository` all inherit
  `Sendable`, and their existentials cross executor boundaries — conformance
  cannot be dropped, only checked vs `@unchecked`.
- A class with mutable (`var`) stored properties can only conform to `Sendable`
  via `@unchecked`, regardless of its dependencies' conformance. This is why
  the five out-of-scope comments' premise ("once the dependency types are
  `Sendable`, the annotation can be dropped") cannot be fulfilled; the user
  confirmed keeping those files as-is.
- No caller injects a `fileManager` argument: the only construction sites are
  `FileExportDirectoryStore()` (`App/GarminSyncIos/GarminSyncIosApp.swift:54`)
  and `FileExportDirectoryStore(exportRoot:)` (three sites in
  `App/Modules/Data/Tests/Export/FileExportDirectoryStoreTests.swift`).

## Design

### R1 — `SendableFileManager` wrapper; `FileExportDirectoryStore` becomes checked `Sendable`

New file `App/Modules/Data/Source/Export/SendableFileManager.swift`:

```swift
public final class SendableFileManager: FileManager, @unchecked Sendable {}
```

with a doc comment recording the invariant: `FileManager` is documented
thread-safe by Apple; the conformance is **`@unchecked`** (checked conformance
does not compile at point of use because `NSFileManager` is
`@_nonSendable(_assumed)` in the SDK); `FileExportDirectoryStore` declares
checked `Sendable` over the wrapper and additionally serializes every access
on its `writeQueue`. The class is `public` because the store's public `init`
exposes it as a parameter type.

`App/Modules/Data/Source/Export/FileExportDirectoryStore.swift` changes:

1. Class declaration: `public final class FileExportDirectoryStore:
   GarminFileExportRepository, Sendable` — the `@unchecked` keyword is dropped;
   conformance is now checked.
2. Stored property: `private let fileManager: SendableFileManager` (was
   `FileManager`). After the change every stored property is a `let` of a
   `Sendable` type (`SendableFileManager`, `URL`, `DispatchQueue`), which is
   exactly what checked `Sendable` conformance requires.
3. `public init(fileManager: SendableFileManager = SendableFileManager(),
   exportRoot: URL? = nil)` — the default becomes a fresh wrapper instance
   (runtime-verified; a new instance is independent of and equivalent to
   `.default` for this use). No caller changes: the app uses
   `FileExportDirectoryStore()` and tests use `exportRoot:` only.
4. `private static func defaultExportRoot(_ fileManager: SendableFileManager)`
   — parameter type updated for consistency (parameter types do not affect
   conformance; either type would compile).
5. Doc comment: remove the "Removal plan: once Foundation marks `FileManager`
   `Sendable`, the annotation can be dropped." sentences; state the invariant
   that remains: `FileManager` is documented thread-safe, every access is
   serialized on `writeQueue`, and the injected wrapper carries checked
   `Sendable` conformance.

### R2 — `BackgroundSyncManager`: comment removal only

In `App/Modules/Data/Source/Background/BackgroundSyncManager.swift`, delete
only the sentence "Removal plan: once BackgroundTasks marks `BGTask`
`Sendable`, the handle is replaced by a direct capture." from the
`BackgroundTaskHandle` doc comment. The `@unchecked Sendable` annotation, the
queue-confinement invariant, and the exactly-once latch documentation remain
verbatim. Rationale (user-confirmed, Q1/Q3): `BGTask` is an Apple Objective-C
framework type that will never gain `Sendable` conformance, so the comment
described a condition that can never occur; the handle is a permanent, sound
design.

### R3 — Explicitly out of scope

`App/Modules/Data/Source/Repositories/BLEGarminRepository.swift`,
`App/Modules/Data/Source/LiveMetricsService.swift`, and
`App/Modules/Data/Source/Sync/GarminFileSyncService.swift` are not modified:
all five "Removal plan" comments and all `@unchecked Sendable` annotations in
them stay byte-identical to base commit 9dcbfdc (user decision Q4).

## Affected files

| Path | Change |
| --- | --- |
| `App/Modules/Data/Source/Export/SendableFileManager.swift` (new) | Public `final` `FileManager` subclass with checked `Sendable` conformance + invariant doc comment |
| `App/Modules/Data/Source/Export/FileExportDirectoryStore.swift` | Inject the wrapper; drop `@unchecked` (checked `Sendable`); remove the "Removal plan" comment; rewrite the doc comment's invariant |
| `App/Modules/Data/Source/Background/BackgroundSyncManager.swift` | Remove the "Removal plan" sentence from the `BackgroundTaskHandle` doc comment only |
| `App/Modules/Data/Tests/Export/FileExportDirectoryStoreTests.swift` | No edits expected (tests inject only `exportRoot:`); run to verify unchanged behavior |

## Owning paths

| Path | Role |
| --- | --- |
| `App/Modules/Data/Source/Export/SendableFileManager.swift` | New wrapper type (R1) |
| `App/Modules/Data/Source/Export/FileExportDirectoryStore.swift` | Wrapper injection, checked `Sendable`, comment removal (R1) |
| `App/Modules/Data/Source/Background/BackgroundSyncManager.swift` | Comment-only removal (R2) |
| `App/Modules/Data/Tests/Export/FileExportDirectoryStoreTests.swift` | Behavioral verification of the store (R1) |
| `App/Modules/Data/Source/Repositories/BLEGarminRepository.swift`, `App/Modules/Data/Source/LiveMetricsService.swift`, `App/Modules/Data/Source/Sync/GarminFileSyncService.swift` | Out of scope — must remain unchanged (R3) |

## Acceptance criteria

- AC1 — Owner: `App/Modules/Data/Source/Export/SendableFileManager.swift`.
  The file defines `public final class SendableFileManager: FileManager,
  @unchecked Sendable` with a doc comment recording why checked conformance
  cannot compile at point of use (`NSFileManager` is `@_nonSendable(_assumed)`
  in the SDK). *Unmet when:* the file is missing, the class is declared with
  checked `Sendable` (which does not compile), or the Data framework target
  fails to compile.
- AC2 — Owner: `App/Modules/Data/Source/Export/FileExportDirectoryStore.swift`.
  The class declares checked `Sendable` (the `@unchecked` keyword is gone), its
  stored `fileManager` property has type `SendableFileManager`, and the file
  contains no "Removal plan" text. *Unmet when:* grep for `@unchecked` or
  "Removal plan" in that file returns a hit, or the stored property type is
  still `FileManager`.
- AC3 — Owner: `App/Modules/Data/Source/Export/FileExportDirectoryStore.swift`
  with `App/Modules/Data/Tests/Export/FileExportDirectoryStoreTests.swift`.
  All existing export tests pass unmodified, and an export write still lands in
  the export root with the correct bytes and modification date. *Unmet when:*
  any `FileExportDirectoryStoreTests` test fails or an export write behaves
  differently from before the change.
- AC4 — Owner: `App/Modules/Data/Source/Background/BackgroundSyncManager.swift`.
  The "Removal plan" sentence is gone from the `BackgroundTaskHandle` doc
  comment, while the `@unchecked Sendable` annotation and the queue-confinement
  and exactly-once latch documentation remain. *Unmet when:* grep for
  "Removal plan" in that file returns a hit, or the `@unchecked Sendable`
  annotation on `BackgroundTaskHandle` was removed or altered.
- AC5 — Owner: `App/Modules/Data/Source/Repositories/BLEGarminRepository.swift`,
  `App/Modules/Data/Source/LiveMetricsService.swift`, and
  `App/Modules/Data/Source/Sync/GarminFileSyncService.swift`. These three files
  are byte-identical to base commit 9dcbfdc — all five "Removal plan" comments
  and all `@unchecked Sendable` annotations unchanged. *Unmet when:* `git diff
  9dcbfdc -- <those paths>` shows any change.
- AC6 — Owner: the changed files listed in Owning paths, validated by the
  Data framework build and test suites. `swiftformat --lint .` and `swiftlint`
  report no issues, the Data framework target builds, and the Data test suites
  (including `FileExportDirectoryStoreTests` and `BackgroundSyncManagerTests`)
  pass. *Unmet when:* any lint job reports an issue, the target fails to
  build, or any Data test fails.

## Validation

1. Build the Data framework target and run the Data test suites via the Xcode
   MCP tools (`mcp_xcode.BuildProject`, `mcp_xcode.RunSomeTests`) — never
   `xcodebuild` directly, per AGENTS.md. This also confirms the checked
   `Sendable` conformance compiles under the Xcode project's Swift 6.0 language
   mode (independently verified with Swift 6.4.4 `-swift-version 6`).
2. `swiftformat --lint .` and `swiftlint` clean (`make check`), per AGENTS.md.
3. `swift build` and `swift test` on macOS still pass for the root SPM package
   (untouched by this change, but required to keep passing per AGENTS.md).
4. Manual smoke test on simulator: trigger a non-FIT download sync — the file
   lands in `Documents/Garmin` with the correct content and modification date.

## Security and privacy

Not applicable: no data-handling, network, or secret changes. File writes stay
in the app's export directory exactly as before; the wrapper changes only the
static type of the `FileManager` reference, not its behavior.

## Compatibility, migration, and rollback

No caller changes: the only construction sites (`FileExportDirectoryStore()`
in `GarminSyncIosApp.swift` and `exportRoot:`-only test constructions) compile
unmodified against the narrowed `fileManager` parameter type
(`SendableFileManager`). No data migration. Rollback is a plain revert of this
change.

## Documentation

Not applicable: no `docs/` page or `AGENTS.md` section describes these
annotations or the removal plans; the changed text is code-level API doc
comments only. No documentation page needs updating.
