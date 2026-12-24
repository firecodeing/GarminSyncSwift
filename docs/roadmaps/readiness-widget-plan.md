# Plan

Home-screen widget extension for the GarminSync iOS app showing the Training
Readiness Score as a stat, in the Field Instrument design system, reading
readiness by recomputing from the app's SQLite database shared through an
App Group container.

Revised plan round — rewritten for base `82aa8e3` (the previous version of
this file was written against old base `80490c8` and assumed SwiftData
persistence and a single app target). Requirement IDs: R1 (widget shows the
score as a stat), R2 (widget UI matches the Field Instrument design system),
R3 (widget reads readiness by recomputing from the shared SQLite database in
the App Group container — R3's meaning is updated from "shared SwiftData
store" to "shared SQLite database").

## What changed on the new base (verified against `82aa8e3`)

- Persistence is now the SQLiteData SPM package (`Sources/Persistence/`: 21
  `@Table` structs, `PersistenceDatabase.makeQueue(path:)` factory; the
  SwiftData schema/migration files are gone). See
  `docs/roadmaps/sqlite-data-replacement-plan.md`.
- The app is split into layer targets: `App/Domain` (framework, pure
  Foundation/Synchronization), `App/Data` (framework, `SyncPersistenceService`
  etc.), `App/Presentation` (framework, `FieldPalette`/`FieldType`/
  `FieldLayout` in `App/Presentation/Common/`, `ReadinessRingView` in
  `App/Presentation/Components/Rings/`), and the thin `App/GarminSyncIos` app
  target (DI composition root). The old `App/GarminSyncIos/Data|Domain|
  Presentation` paths no longer exist.
- The SQLite database currently lives in Application Support
  (`SyncPersistenceService.defaultDatabasePath`, verified); sharing it with a
  widget requires moving it to an App Group container.

## Confirmed user decisions (interview rounds Q1–Q3, re-confirmed against the new base)

- **D1 (Q1=B) — Shared store.** The app and the widget extension share one
  SQLite database file located in an App Group container (SQLiteData/GRDB,
  not SwiftData). The widget recomputes the Training Readiness Score from
  that store using the existing Domain insights pipeline
  (`HealthStatsRepository` → `HealthInsights` → `ReadinessComputer`).
- **D2 (Q2=B) — No migration.** The shared store starts empty; users re-sync.
  The accepted data-loss tradeoff is unchanged in kind: at decision time the
  app's live store was SwiftData and the user accepted that moving the store
  abandons its data; on the new base the same move abandons the current live
  store — the Application Support SQLite database created by the
  sqlite-data replacement. This is recorded explicitly because it is a new
  instance of the accepted tradeoff (the sqlite-data plan's own A1 already
  established the project stance that store replacements discard on-device
  sync history). No migration or copy code is added.
- **D3 (Q3=B) — Widget sizes and content.** The extension supports
  `systemSmall` and `systemMedium`.
  - `systemSmall`: the score as a large number in the band color with the band
    label below it; a placeholder ("Sync your watch for readiness",
    `FieldType` caption, `FieldPalette.labelSecondary`) when the shared store
    has no computable readiness.
  - `systemMedium`: additionally the five component sub-scores (HRV, Resting
    HR, sleep, load, recovery) as small labeled rows in `FieldType`, using the
    same labels the app uses in `ReadinessDetailScreen`.

## Architect-determined decisions (implementation details, open for objection at review)

These resolve the open questions raised by the base change. They are facts or
implementation choices I resolved myself; recorded so the user can object
before build starts.

- **A1 — App Group identifier:** `group.com.garminsync.shared`. Both the app
  target and the widget extension target carry the
  `com.apple.security.application-groups` entitlement listing it.
- **A2 — Widget depends on the Domain and Presentation framework targets
  (resolves open question b and d).** App extensions can embed dynamic
  frameworks; this is verified viable here because `Domain` imports only
  `Foundation`/`Synchronization` and `Presentation` imports only system
  frameworks (`SwiftUI`, `UIKit`, `Charts`, `CoreGraphics`,
  `UniformTypeIdentifiers`) plus `Domain` — both load cleanly in the widget
  process. The widget target declares target dependencies on `Domain` and
  `Presentation` (explicitly, since Xcode requires direct links for direct
  imports) and compiles no shared sources. This replaces the old plan's
  XcodeGen shared-sources approach: every file stays in its layer, and the
  widget consumes the public API (`FieldPalette`, `FieldType`, `FieldLayout`,
  `HealthInsights`, `HealthStatsRepository`, `ReadinessScore`,
  `ReadinessBand` are all `public`). Note: `ReadinessRingView` itself is
  internal to `Presentation` and is not reusable from the widget (see A6).
- **A3 — Widget data access: Persistence package + minimal widget-local
  repository (resolves open question a).** The widget target depends on the
  SPM products `Persistence` and `SQLiteData` and opens the shared database
  at the App Group container URL via `PersistenceDatabase.makeQueue(path:)`.
  The widget does **not** depend on the `Data` framework: `Data` pulls
  `GarminCore`/`GarminProtobuf`/`BLEKit`/`HealthKitExport` (FIT SDK,
  SwiftProtobuf, CoreBluetooth, HealthKit) into the widget, and
  `SyncPersistenceService` has `fatalError` paths (lazy database creation)
  that are unacceptable in the widget, which must degrade to its placeholder
  on any store failure. Instead the widget implements a widget-local
  `SharedStoreHealthStatsRepository: HealthStatsRepository` with the minimal
  query logic mirroring `SyncPersistenceService+HealthStats` and
  `+Insights` (five protocol methods over the `Persistence` `@Table` types),
  then runs the shared `HealthInsights` use case and reads
  `InsightsSnapshot.readiness`. Divergence between the two repository
  implementations is guarded by the R3.3 equivalence test (identical
  fixtures through both implementations must produce identical readiness).
- **A4 — Shared store location.** Both sides resolve
  `<AppGroupContainer>/persistence.sqlite` where the container is
  `FileManager.default.containerURL(forApplicationGroupIdentifier:
  "group.com.garminsync.shared")`. The identifier literal appears at both
  call sites (`SyncPersistenceService.defaultDatabasePath` in `App/Data`,
  `SharedStore.swift` in the widget); R3.1 guards against divergence
  (widget placeholder while the app shows data).
- **A5 — Cross-process concurrency (new, required by SQLite).** The app is
  the writer and the widget is a reader in a separate process. GRDB's
  defaults (`journalMode = .default`, `busyMode = .immediateError`, verified
  in the pinned GRDB 7.12.1) would make widget reads fail with immediate
  `SQLITE_BUSY` errors while the app holds a write transaction. Therefore
  `PersistenceDatabase.makeQueue(path:)` applies a file-backed configuration
  of WAL journal mode plus a retry busy mode to every file-backed queue
  (in-memory test queues, `path == nil`, keep the defaults). WAL is a
  persistent property of the database file, so once the app creates the
  shared store both processes coordinate through it. `SQLiteData` re-exports
  `GRDB.Configuration`/`DatabaseQueue` (verified), so no new package
  dependency is needed. This is the only change to `Sources/Persistence/`
  in this item.
- **A6 — R2 interpretation.** The widget matches the Field Instrument design
  system through the public `FieldPalette` colors, `FieldType` typography,
  and `FieldLayout` metrics from the `Presentation` framework. The band →
  color mapping (ready→`FieldPalette.green`, moderate→`FieldPalette.amber`,
  recover→`FieldPalette.red`) is duplicated as a small `switch` in the widget
  view because `ReadinessRingView`'s mapping is `private` to `Presentation`;
  the 140pt ring gauge itself is not rendered (D3 settled a stat layout).
  Divergence is guarded by widget unit tests pinning the mapping (R2.1).
- **A7 — Tap behavior:** tapping the widget opens the app via `widgetURL`.
  Deep-linking directly to `ReadinessDetailScreen` is out of scope: the app
  has no deep-link or navigation-route infrastructure today.
- **A8 — Refresh.** The app calls `WidgetCenter.shared.reloadAllTimelines()`
  when a sync completes. The call cannot live in `Domain` (Domain is
  WidgetKit-free by layering), so a small `WidgetReloadObserver` lives in the
  app target (`App/GarminSyncIos/`, the DI composition root): it subscribes
  to the sync pipeline's progress stream and reloads when the pipeline
  returns to idle after activity without failure. The reloader is an
  injected closure so the observer is unit-testable. The widget timeline
  also declares a periodic refresh (next hour) so it updates without the
  app running. WidgetKit's async timeline API (iOS 17+) is used; the
  deployment target is iOS 18.
- **A9 — Fonts in the extension.** The widget bundle includes the four IBM
  Plex font files (from `App/GarminSyncIos/Resources/Fonts/`) as resources
  and declares them via `UIAppFonts` in the widget's `Info.plist` so
  `FieldType`'s `Font.custom` PostScript names resolve inside the extension;
  a widget-target test mirrors `FieldTypeTests` to prove resolution.
  Recorded risk: if custom fonts do not resolve in the extension, the score
  falls back to system monospaced digits.
- **A10 — Localization.** The widget target has its own strings catalog
  (`Localizable.xcstrings`) with the same keys and values the app uses:
  band labels "Ready"/"Moderate"/"Recover" (same keys as
  `ReadinessRingView`), component labels "HRV"/"Resting HR"/"Sleep"/"Load"/
  "Recovery" (same as `ReadinessDetailScreen`), the placeholder string, and
  the accessibility format "Training readiness %d of 100, %@". The widget
  target sets `SWIFT_EMIT_LOC_STRINGS: YES`.
- **A11 — Device selection and placeholder conditions.** The timeline picks
  the `Device` row with the most recent `lastSyncDate`. The placeholder entry
  (rather than a crash or a "0" score) is produced when: the App Group
  container URL is unavailable, the database cannot be opened, no device row
  exists, or `HealthInsights` returns no computable readiness (D2 fresh-store
  state). Store errors are logged with `os.log` and swallowed into the
  placeholder.
- **A12 — Widget tests.** A `GarminSyncIosWidgetTests` unit-test target
  depends on the `GarminSyncIosWidget` extension target plus `Data`, `Domain`,
  `Presentation`, `Persistence`, and `SQLiteData`, so the R3.3 equivalence
  test can run both repository implementations (widget-local and
  `SyncPersistenceService`) against identical seeded fixtures. If Xcode
  cannot host tests that depend on an extension target, fall back to
  compiling only the widget's pure-logic files into the test target via
  XcodeGen shared sources (test target only, never production).

## External setup required

- **Apple Developer portal (blocking device builds and signing):** enable the
  App Groups capability for the app ID and register
  `group.com.garminsync.shared`. Without it, codesigning fails with a missing
  `com.apple.security.application-groups` entitlement error. Code
  implementation can proceed before this; builds for device cannot.
- Device builds additionally need `signing.env` (copy `signing.env.example`,
  fill in the team ID) per `AGENTS.md`.

## Owning paths

### Create

- `App/GarminSyncIosWidget/ReadinessWidget.swift` — `@main` Widget
  declaration: kind, configuration, supported families `.systemSmall` and
  `.systemMedium`, timeline provider.
- `App/GarminSyncIosWidget/ReadinessTimelineProvider.swift` — `TimelineProvider`
  (async `getTimeline`): opens the shared store, picks the device, runs
  `HealthInsights`, produces entries; declares the refresh policy.
- `App/GarminSyncIosWidget/ReadinessEntry.swift` — timeline entry model (score,
  band, sub-scores, date) or placeholder state.
- `App/GarminSyncIosWidget/ReadinessWidgetView.swift` — small and medium
  layouts per D3, band color/label mapping (A6), accessibility label,
  `widgetURL`.
- `App/GarminSyncIosWidget/SharedStore.swift` — resolves the App Group
  container database URL (A4) and opens the queue via
  `PersistenceDatabase.makeQueue(path:)`; placeholder-on-failure wrapper (A11).
- `App/GarminSyncIosWidget/SharedStoreHealthStatsRepository.swift` —
  widget-local `HealthStatsRepository` conformance over the shared database
  (A3); takes an injected `DatabaseQueue` so tests can use an in-memory one.
- `App/GarminSyncIosWidget/Info.plist` — `NSExtension` with point identifier
  `com.apple.widgetkit-extension`; `UIAppFonts` for the IBM Plex fonts (A9).
- `App/GarminSyncIosWidget/GarminSyncIosWidget.entitlements` —
  `com.apple.security.application-groups` = `group.com.garminsync.shared`.
- `App/GarminSyncIosWidget/Localizable.xcstrings` — widget strings (A10).
- `App/GarminSyncIosWidgetTests/` — widget unit tests (band→color mapping,
  font resolution, entry mapping, repository queries against an injected
  in-memory queue, accessibility label, R3.3 equivalence test).
- `App/GarminSyncIos/WidgetReloadObserver.swift` — sync-completion →
  `WidgetCenter.shared.reloadAllTimelines()` observer with injected reloader
  (A8).
- IBM Plex font files wired into the widget bundle resources (from
  `App/GarminSyncIos/Resources/Fonts/`).

### Modify

- `App/project.yml` — new `GarminSyncIosWidget` app-extension target
  (dependencies: targets `Domain` + `Presentation`; package products
  `Persistence` + `SQLiteData`; entitlements; Info.plist; font resources;
  `SWIFT_EMIT_LOC_STRINGS`), new `GarminSyncIosWidgetTests` unit-test target.
- `App/GarminSyncIos/GarminSyncIos.entitlements` — add
  `com.apple.security.application-groups` = `group.com.garminsync.shared`.
- `App/Data/Sync/SyncPersistenceService.swift` — production store location
  moves from Application Support to the App Group container (A4, D1); the
  `database` injection for tests is unchanged.
- `Sources/Persistence/PersistenceDatabase.swift` — `makeQueue(path:)`
  applies WAL journal mode + retry busy mode to file-backed queues (A5).
- `App/GarminSyncIos/GarminSyncIosApp.swift` — wire `WidgetReloadObserver`
  to the sync pipeline progress stream (A8).

## Implementation

### 1. Project structure (`App/project.yml`)

- New target `GarminSyncIosWidget`, `type: app-extension`, platform iOS.
  Sources: `GarminSyncIosWidget/`. Dependencies: targets `Domain` and
  `Presentation`; package `GarminSync` product `Persistence`; package
  `sqlite-data` product `SQLiteData`. No new package dependency is
  introduced (both products already exist in `App/project.yml`).
- Settings: `PRODUCT_BUNDLE_IDENTIFIER: com.garminsync.GarminSyncIosWidget`,
  `INFOPLIST_FILE: GarminSyncIosWidget/Info.plist`,
  `CODE_SIGN_ENTITLEMENTS: GarminSyncIosWidget/GarminSyncIosWidget.entitlements`,
  `SWIFT_EMIT_LOC_STRINGS: YES`, `SWIFT_VERSION: 6.0`, deployment target iOS
  18.0 (inherited).
- New unit-test target `GarminSyncIosWidgetTests` depending on
  `GarminSyncIosWidget`, `Domain`, `Data`, `Presentation`, package products
  `Persistence` and `SQLiteData` (A12).
- After `cd App && xcodegen`, verify the generated project embeds
  `Domain.framework` and `Presentation.framework` for the app-extension
  target (a missing embed phase surfaces at build/run time as a dyld
  "library not loaded" error); ensure the embed before building. Never
  commit the generated `.xcodeproj`.

### 2. Shared store configuration

- App: `SyncPersistenceService.defaultDatabasePath` changes from the
  Application Support directory to
  `FileManager.default.containerURL(forApplicationGroupIdentifier:
  "group.com.garminsync.shared")` + `persistence.sqlite` (A4). Test-injected
  databases (in-memory) are untouched.
- `PersistenceDatabase.makeQueue(path:)`: when `path` is non-nil, open the
  queue with a `GRDB.Configuration` (re-exported by SQLiteData) setting
  `journalMode = .wal` and a retry `busyMode`; when `path` is nil (tests),
  keep the current defaults (A5). The schema-creation migrator is unchanged.
- Widget: `SharedStore.swift` resolves the same container URL and calls
  `PersistenceDatabase.makeQueue(path:)` — both processes therefore open the
  identical store with identical journal configuration.

### 3. Widget target

- `ReadinessTimelineProvider.swift`: on each (async) timeline request, open
  the shared store via `SharedStore`, pick the device with the most recent
  `lastSyncDate`, run `HealthInsights(repository:).execute(deviceId:now:)`
  through `SharedStoreHealthStatsRepository`, and emit an entry with the
  readiness score, band, and five sub-scores — or a placeholder entry on any
  failure or absent readiness (A11). Refresh policy: periodic (`.after` the
  next hour) plus app-initiated reloads (A8).
- `ReadinessWidgetView.swift`: small layout = score in the band color at a
  large `FieldType` numeric-style size with the band label below; medium adds
  the five labeled sub-score rows; placeholder per D3 when readiness is nil.
  Band color mapping per A6. Combined accessibility label in the same format
  as `ReadinessRingView` ("Training readiness %d of 100, %@"). `.widgetURL`
  opening the app (A7). Spacing/insets from `FieldLayout` constants (A6).
- `SharedStoreHealthStatsRepository.swift`: the five `HealthStatsRepository`
  requirements over the `Persistence` `@Table` types (`ActivitySample`,
  `SleepSession`, `HrvSample`, …), mirroring the mapping logic of
  `SyncPersistenceService+HealthStats` and `+Insights`, with an injected
  `DatabaseQueue` for testability (A3).

### 4. App-side changes

- `GarminSyncIos.entitlements`: add the App Group (A1).
- `SyncPersistenceService.swift`: shared store location (section 2).
- `PersistenceDatabase.swift`: file-backed WAL configuration (section 2).
- `WidgetReloadObserver.swift` + wiring in `GarminSyncIosApp.swift`: on sync
  completion, call `WidgetCenter.shared.reloadAllTimelines()` (A8).

## Acceptance criteria

### R1 — Widget extension shows the Training Readiness Score as a stat

- **R1.1** — The regenerated project contains a `GarminSyncIosWidget`
  app-extension target whose `Info.plist` declares the
  `com.apple.widgetkit-extension` point and whose widget supports exactly
  `.systemSmall` and `.systemMedium` (owners: `App/project.yml`,
  `App/GarminSyncIosWidget/Info.plist`,
  `App/GarminSyncIosWidget/ReadinessWidget.swift`). Unmet when: `cd App &&
  xcodegen` produces no widget target, the extension point is missing
  (`pluginkit -v` shows no widgetkit extension), or a third family is
  supported. Verification: regenerate, build, inspect with `pluginkit -v`.
- **R1.2** — With synced data in the shared store, both widget sizes render
  the readiness score number; with an empty shared store (fresh install or
  post-update per D2) both render the placeholder text instead of a number
  (owners: `App/GarminSyncIosWidget/ReadinessTimelineProvider.swift`,
  `App/GarminSyncIosWidget/ReadinessWidgetView.swift`). Unmet when: an empty
  store yields a "0" score or a crash instead of the placeholder, or a
  populated store yields the placeholder. Verification: widget unit test on
  entry mapping plus simulator widget gallery check.
- **R1.3** — The `systemMedium` layout renders the five component sub-score
  rows (HRV, Resting HR, sleep, load, recovery) with the snapshot's values;
  the `systemSmall` layout renders no component rows (owner:
  `App/GarminSyncIosWidget/ReadinessWidgetView.swift`). Unmet when: a medium
  entry omits a component row or the small layout shows components.
  Verification: unit test asserting per-family content.
- **R1.4** — Tapping the widget opens the app (owner:
  `App/GarminSyncIosWidget/ReadinessWidgetView.swift`). Unmet when: no
  `widgetURL` is set and tapping does nothing. Verification: review plus
  simulator tap.

### R2 — Widget UI matches the Field Instrument design system

- **R2.1** — Score and band label use the band color mapping identical to
  `ReadinessRingView`: ready→`FieldPalette.green`, moderate→`FieldPalette.amber`,
  recover→`FieldPalette.red` (owners: `App/Presentation/Common/FieldPalette.swift`
  via the widget's `Presentation` dependency; mapping in
  `App/GarminSyncIosWidget/ReadinessWidgetView.swift`). Unmet when: a ready
  score renders in any color other than `FieldPalette.green` (likewise for
  the other bands). Verification: widget unit test asserting the band→color
  mapping.
- **R2.2** — Typography uses `FieldType` styles (score in the mono numeric
  style, labels in label/caption styles) and the IBM Plex PostScript names
  resolve inside the widget bundle (owners: shared
  `App/Presentation/Common/FieldType.swift`;
  `App/GarminSyncIosWidget/Info.plist` `UIAppFonts`). Unmet when: `UIFont`
  with name `IBMPlexMono-Medm`, `IBMPlexSans-SmBld`, `IBMPlexSans-Medm`, or
  `IBMPlexSans` returns nil in the widget target (silent system-font
  fallback). Verification: widget test mirroring
  `App/GarminSyncIosTests/Presentation/FieldTypeTests.swift`.
- **R2.3** — Widget layout metrics come from `FieldLayout` constants (spacing
  scale, insets), not duplicated literals (owners: shared
  `App/Presentation/Common/FieldLayout.swift`;
  `App/GarminSyncIosWidget/ReadinessWidgetView.swift`). Unmet when: review
  finds a widget layout literal duplicating a `FieldLayout` value.
  Verification: review.
- **R2.4** — Band labels and component labels match the app's strings
  ("Ready"/"Moderate"/"Recover"; "HRV"/"Resting HR"/"Sleep"/"Load"/"Recovery")
  (owners: `App/GarminSyncIosWidget/Localizable.xcstrings`; app references
  `App/Presentation/Components/Rings/ReadinessRingView.swift` and
  `App/Presentation/Screens/Insights/ReadinessDetail/ReadinessDetailScreen.swift`).
  Unmet when: the widget shows different text than the app for the same band
  or component. Verification: string comparison in a widget test or review.
- **R2.5** — Each widget entry view combines score and band into an
  accessibility label in the same format as `ReadinessRingView`
  ("Training readiness %d of 100, %@") (owner:
  `App/GarminSyncIosWidget/ReadinessWidgetView.swift`). Unmet when: the score
  has no accessibility label or a different format. Verification:
  accessibility-label unit test.

### R3 — Widget reads readiness by recomputing from the shared SQLite database

- **R3.1** — App and widget open the same SQLite database at App Group
  `group.com.garminsync.shared`: `SyncPersistenceService.defaultDatabasePath`
  and `SharedStore` both resolve
  `<containerURL(forApplicationGroupIdentifier: "group.com.garminsync.shared")>/persistence.sqlite`,
  and the app's production store no longer lives in Application Support
  (owners: `App/Data/Sync/SyncPersistenceService.swift`,
  `App/GarminSyncIosWidget/SharedStore.swift`). Unmet when: the widget reads
  an empty store while the app shows synced data, or vice versa (e.g. the
  widget always shows the placeholder while the app dashboard shows a score),
  or `defaultDatabasePath` still resolves under Application Support.
  Verification: run the app, sync or seed data, open the widget on the
  simulator; plus a test asserting both resolve to the same container URL.
- **R3.2** — Both targets carry the `com.apple.security.application-groups`
  entitlement listing `group.com.garminsync.shared` (owners:
  `App/GarminSyncIos/GarminSyncIos.entitlements`,
  `App/GarminSyncIosWidget/GarminSyncIosWidget.entitlements`). Unmet when:
  codesigning fails with a missing app-groups entitlement error, or
  `FileManager.default.containerURL(forApplicationGroupIdentifier:)` returns
  nil in the widget. Verification: build plus
  `codesign -d --entitlements :-` inspection of both binaries.
- **R3.3** — The widget recomputes readiness through the shared Domain
  pipeline and matches the app for identical store contents: given identical
  persisted samples, the widget entry's score and sub-scores equal what
  `HealthInsights` computes through `SyncPersistenceService` for the same
  device and date (owners:
  `App/GarminSyncIosWidget/SharedStoreHealthStatsRepository.swift` using the
  shared `HealthInsights`/`ReadinessComputer` from the `Domain` framework).
  Unmet when: the widget score differs from the app's
  `InsightsSnapshot.readiness` for identical store contents. Verification:
  widget unit test seeding an injected in-memory queue with fixture samples
  through both repository implementations and asserting identical readiness
  (mirroring the fixtures in
  `App/GarminSyncIosTests/Domain/HealthInsightsTests.swift`).
- **R3.4** — A completed sync triggers a widget timeline reload so the widget
  reflects new data without waiting for the next scheduled refresh (owner:
  `App/GarminSyncIos/WidgetReloadObserver.swift`, wired in
  `App/GarminSyncIos/GarminSyncIosApp.swift`). Unmet when: a sync completes
  but `WidgetCenter.shared.reloadAllTimelines()` is never called and the
  widget keeps the pre-sync score until the next timeline date. Verification:
  `WidgetReloadObserver` unit test with an injected reloader spy fed a
  progress stream that returns to idle after activity.
- **R3.5** — No data migration: the diff contains no code copying data from
  the old SwiftData store or the old Application Support SQLite store; after
  an update, installs whose data exists only in those stores show the
  placeholder until re-sync (owner: `App/Data/Sync/SyncPersistenceService.swift`
  — location change only, per D2). Unmet when: any migration/copy code
  appears, or the widget shows data sourced from an old store. Verification:
  diff review plus an upgrade-scenario manual test.
- **R3.6** — The shared store is opened in WAL journal mode with a retry busy
  mode for file-backed queues, so a widget read during an app write
  transaction does not fail with an immediate `SQLITE_BUSY` error (owners:
  `Sources/Persistence/PersistenceDatabase.swift`,
  `App/GarminSyncIosWidget/SharedStore.swift`). Unmet when: a read on a second
  queue opens against the same file while a write transaction is held open on
  the first queue throws instead of succeeding (or retrying). Verification:
  unit test with two `DatabaseQueue`s on the same temp file, one holding a
  write transaction while the other reads.

## Tests

- New `App/GarminSyncIosWidgetTests` target: band→color mapping, font
  resolution (mirror `FieldTypeTests`), entry mapping (score vs placeholder),
  repository queries against an injected in-memory queue (mirror
  `HealthStatsRepositoryTests`), accessibility label format, R3.3 equivalence
  test, R3.6 cross-queue WAL test.
- New app-target test for `WidgetReloadObserver` (injected reloader spy) in
  `App/GarminSyncIosTests/`.
- Existing app tests must keep passing, in particular
  `SyncPersistenceServiceTests` (store location change),
  `HealthInsightsTests`, `FieldTypeTests`, and `FieldPaletteContrastTests`
  (shared files unchanged), plus `Tests/PersistenceTests` via `swift test`
  (WAL configuration change to `makeQueue`).
- All Swift code must pass `swiftformat --lint .` and `swiftlint` per
  `AGENTS.md`.

## Documentation

- `docs/ARCHITECTURE.md` and `docs/architecture/persistence.md`: short
  onboarding notes at concept level that the iOS app ships a home-screen
  widget extension which shares the app's local database through an App Group
  container, and that the database now lives in that container rather than
  Application Support. No file inventories, symbol names, or config values.
  The document stage owns these edits.

## Security and privacy

- Readiness data remains on-device in the App Group container; no network
  transfer is added. The App Group extends store access to the app's own
  widget extension only (standard App Group trust model). No secrets are
  involved; the App Group identifier is not a secret. File protection stays
  at the platform default, unchanged from the sqlite-data replacement plan.

## Migration and rollback

- D2: no data migration; the shared store starts empty (accepted tradeoff).
  This abandons data in both the old SwiftData store (already accepted by the
  sqlite-data item's A1) and the current Application Support SQLite store —
  recorded explicitly as a new instance of the same accepted tradeoff.
- Rollback: removing the widget target and reverting
  `SyncPersistenceService` to the Application Support store strands any data
  written to the shared store — roll back before users sync against the
  shared store, or accept a re-sync.

## Compatibility

- Deployment target iOS 18.0. WidgetKit async timeline APIs require iOS 17+;
  `systemSmall`/`systemMedium` families require iOS 14+; App Groups require
  iOS 14+. SQLiteData 1.13.0 / GRDB 7.12.1 are pinned in `Package.resolved`;
  the WAL `Configuration` API used by A5 is present in the pinned GRDB
  (verified). App extensions embedding the `Domain` and `Presentation`
  dynamic frameworks is supported Xcode behavior; the embed is verified
  after `xcodegen` (section 1).

## Rollout and validation

1. Complete the external setup (Apple Developer portal App Groups
   registration for `group.com.garminsync.shared`).
2. `cd App && xcodegen`; verify the widget target's framework embeds; build
   with the Xcode MCP tools (never `xcodebuild` directly).
3. Run the app and widget unit tests.
4. Simulator validation: fresh install shows the placeholder in both widget
   sizes; after syncing (or seeding data via the DEBUG menu) both sizes show
   the score, medium shows the five component rows; light and dark
   appearances; tapping opens the app; the widget updates after a sync
   without manual refresh; the widget renders while a sync write is in
   flight (WAL cross-process read).
5. Device build with `signing.env` for portal-signed validation.
