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

- one public type per file, with the license header on top;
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
`App/GarminSyncIos/`, regenerate with:

```bash
cd App && xcodegen
```

The app target `GarminSyncIos` (iOS, SwiftUI) depends on the local package
products `GarminCore`, `GarminProtobuf`, and `BLEKit`. XcodeGen spec and
usage references are in `App/tmp/`.
