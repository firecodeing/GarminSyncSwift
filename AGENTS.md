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
`App/Domain/`, `App/Persistence/`, `App/Data/`, `App/Presentation/`, or
`App/GarminSyncIos/`, regenerate with:

```bash
cd App && xcodegen
```

Use `make configure` to regenerate.

The app is split into six Xcode targets: the `Domain`, `Persistence`, `Data`,
and `Presentation` frameworks, the thin `GarminSyncIos` app target (DI
composition root and resources), and the home-screen widget extension.
`Domain` has no dependencies; `Presentation` depends on `Domain` only and is
the only layer that localizes; `Persistence` is a leaf infrastructure
framework (sources at `App/Persistence/`) depending only on the sqlite-data
package products (`SQLiteData`, `GRDB`, `StructuredQueriesSQLite`); `Data`
depends on `Domain`, the `Persistence` framework, and the local package
products `GarminCore`, `GarminProtobuf`, and `GarminEntities`; the app target
depends on the frameworks and no package products. The sqlite-data, GRDB, and
swift-structured-queries packages are declared only in `App/project.yml` — the
root SPM package no longer depends on them.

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
