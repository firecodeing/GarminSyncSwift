# Agent guidance

## Before committing

Always run SwiftFormat and SwiftLint before every commit and fix all
reported issues:

```bash
swiftformat --lint .
swiftlint
```

Both tools are configured in this repository (`.swiftformat`,
`.swiftlint.yml`) and run as a CI lint job on every push and pull request.
If they are not available in the local environment, apply their rules
manually before committing — in particular:

- access control on declarations, not on `extension` keywords
  (`--extensionacl on-declarations`);
- `@Test` and other declaration attributes on their own line
  (`--funcattributes prev-line`, `--typeattributes prev-line`);
- no redundant `self.`, no force unwraps/casts, lines max 120 chars.

A commit that fails the CI lint job must be fixed before moving on to the
next task.

## XcodeGen project

The iOS app Xcode project is generated, not hand-edited. The source of truth
is `App/project.yml`; the generated `App/GarminSyncIos.xcodeproj` should not
be committed. After changing `project.yml` or adding source files under
`App/Modules/<Framework>/Source` (or a framework's `Tests/`),
`App/TestSupport/`, or `App/GarminSyncIos/`, regenerate with:

```bash
cd App && xcodegen
```

Use `make configure` to regenerate.

Each app framework lives under `App/Modules/<Framework>/` with `Source/` and
`Tests/`. Every framework has a dedicated unit-test target (`DomainTests`,
`DataTests`, `PresentationTests`, `PersistenceTests`) alongside
`GarminSyncIosTests` and `GarminSyncIosWidgetTests`; all six are listed in the
`GarminSyncIos` scheme's `testTargets`. Each framework test target depends on
its own framework and the `GarminSyncIos` app target (wired as TEST_HOST);
`PresentationTests` additionally depends on `Data`.

The app is split into the `Domain`, `Persistence`, `Data`, and `Presentation`
frameworks, the thin `GarminSyncIos` app target (DI composition root and
resources), the home-screen widget extension, and the test bundles above.
`Domain` has no dependencies; `Presentation` depends on `Domain` only and is
the only layer that localizes; `Persistence` is a leaf infrastructure
framework (sources at `App/Modules/Persistence/Source`) depending only on the
sqlite-data package products (`SQLiteData`, `GRDB`, `StructuredQueriesSQLite`);
`Data` depends on `Domain`, the `Persistence` framework, and the local package
products `GarminCore`, `GarminProtobuf`, and `GarminEntities`; the app target
depends on the frameworks and no package products. The sqlite-data, GRDB, and
swift-structured-queries packages are declared only in `App/project.yml` — the
root SPM package no longer depends on them.

## SPM package notes

The root package declares iOS only. `DebugLogRecorder` in
`Sources/GarminCore/Utils/DebugLogging.swift` guards its state with `NSLock`
on purpose: do not reintroduce platform-gated concurrency primitives (e.g.
`Synchronization.Mutex`) there, or `swift build`/`swift test` on macOS break
again. Both commands must keep passing on macOS.

## Building and testing the iOS app

Always use the Xcode MCP tools (`mcp_xcode.*`) for building, testing, and
inspecting the iOS app — never `xcodebuild` directly. The MCP tools integrate
with Xcode and provide better error reporting and test result parsing.
Available tools include `mcp_xcode.BuildProject`, `mcp_xcode.RunAllTests`,
`mcp_xcode.RunSomeTests`, `mcp_xcode.GetBuildLog`, and
`mcp_xcode.XcodeListRunDestinations`. If the MCP tools are unavailable, report
that instead of falling back to `xcodebuild`.

For device builds, copy `signing.env.example` to `signing.env` and fill in your
Apple Developer team ID. `signing.env` and the generated `App/signing.yml` are
git-ignored; `make configure` renders `signing.env` into `App/signing.yml`,
which `App/project.yml` includes so the generated project carries the signing
settings. When `signing.env` is missing a warning is printed and simulator
builds and tests still work.
