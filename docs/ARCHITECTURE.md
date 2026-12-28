# Architecture

Port of the Garmin sync implementation from Gadgetbridge (Android, Java/Kotlin)
to iOS (Swift).

Only **communicator v2** is ported. Every modern Garmin watch (2018+, including
the vívoactive 5) uses the multilink GFDI service
`6a4e2800-667b-11e3-949a-0800200c9a66`; the v1 legacy communicator is not
needed. MLR (multilink reassembly used for PRG/watch-app installs) is deferred.

## Module layout

| Module | Purpose | Android counterpart |
|---|---|---|
| `GarminCore` | GFDI framing (COBS), CRC-16, XXTEA, message layer, GDI protobuf types, FIT file parsing (typed parsers over the FIT Swift SDK), real-time metrics sessions | `service/devices/garmin/` (framing + `messages/`) |
| `GarminProtobuf` | SwiftProtobuf-generated GDI messages, subset in `Protos/garmin/`, plus the `FileSyncServiceHandler`/`ProtobufMessageHandler` message handlers | `GBProtobufGenerator/src/main/proto/garmin/*.proto` |
| FIT encoding (planned) | FIT file encoding via the official Garmin FIT Swift SDK (parsing is implemented in `GarminCore`) | `service/devices/garmin/fit/` |
| `GarminDevice` (planned) | Session, auth negotiation, file sync engine (communicator v2 core already in `GarminCore`) | `GarminSupport.java`, `FileTransferHandler` |
| `BLEKit` | CoreBluetooth central + ML transport (scan, connect, state restoration, reconnect backoff) | `service/btle/` |
| `Persistence` (app framework) | SQLiteData `@Table` models (device, activity samples and records, workouts and laps, sleep sessions and assessments, vitals such as stress, HRV, weight and blood pressure, PAI) | GreenDAO schema, `devices/garmin/*SampleProvider` |
| `Domain` (app framework) | Innermost app layer: entities, use cases, repository protocols. Pure business logic, no dependencies | Android app module |
| `Data` (app framework) | Repository and service implementations; depends on `Domain` plus the infrastructure packages | Android app module |
| `Presentation` (app framework) | SwiftUI UI: scan/pair/dashboard/live metrics/settings; depends only on `Domain`; the only layer that localizes | Android app UI |
| `GarminSyncIos` (app) | Thin app target: DI composition root and resources; wires the three frameworks together | Android app UI |

The app's Xcode targets — the four layer frameworks, the app target, and
the home-screen widget extension — are generated from `App/project.yml`;
the remaining packages above are products of the root SPM package
(`Package.swift`). Each app framework lives under `App/Modules/<Framework>/`
with its sources in `Source/` and its tests in `Tests/`, and has a
dedicated unit-test target; the app scheme runs every test bundle.

## Dependencies

- **apple/swift-protobuf** — GDI message bindings generated from
  Gadgetbridge's proto files (only the subsets actually used are copied).
- **garmin/fit-swift-sdk** — official Garmin FIT SDK replaces Gadgetbridge's
  custom 6,650-line FIT codec; Gadgetbridge's FIT test files are used as
  golden fixtures.

## Documentation

Detailed architecture topics are split into focused documents:

| Document | Topic |
|---|---|
| [Protocol Layers](architecture/protocol-layers.md) | BLE transport, COBS framing, GFDI messages, encryption, auth negotiation, GDI protobuf, communicator v2, file transfer, file sync service |
| [BLE Transport](architecture/ble-transport.md) | CoreBluetooth wrapper (`BLEKit`), central management, peripheral connections, reconnection |
| [FIT Parsing](architecture/fit-parsing.md) | FIT file decoding via the Garmin FIT Swift SDK, typed parsers for activity, monitoring, sleep, HRV and vitals files |
| [Persistence](architecture/persistence.md) | SQLiteData models and local storage |
| [Localization](architecture/localization.md) | String translatability requirements and String Catalog usage |
| [Testing](architecture/testing.md) | Test strategy, frameworks, and coverage |
| [Design System](architecture/design-system.md) | Vital palette roles, system typography, the card grammar, the HTML-parity principle, and its recorded deviations |
| [Insights](architecture/insights.md) | How insights are computed from synced daily totals, and the honest empty states when the input is missing |
| [Phases](architecture/phases.md) | Development roadmap and milestones |

## App architecture (clean architecture)

The iOS app follows clean architecture with three layers, each an Xcode
framework target, plus a thin app target:

```
Domain (Entities + Use Cases + Repository Protocols)   — no dependencies
   ↑
   ├── Data (Repository + Service Implementations)     — Domain + the Persistence framework + infrastructure packages
   └── Presentation (SwiftUI Views + ViewModels)       — Domain only
```

- **Domain** — entities, use cases, and repository protocols. Pure business
  logic; the target declares no dependencies, so no Domain file can import an
  infrastructure package or another app framework.
- **Presentation** — SwiftUI views and view models. Depends only on `Domain`;
  view models depend only on use cases, never on repositories directly. Views
  are pure layout: they render the state their view model provides and hold no
  text, color, or value-mapping decisions of their own. It is the only layer
  that localizes.
- **Data** — repository and service implementations. Depends on `Domain`,
  the `Persistence` framework, and the infrastructure packages (`GarminCore`,
  `GarminProtobuf`, `GarminEntities`).

The target dependencies in `App/project.yml` are the enforcement mechanism
for the strict layer boundaries: a forbidden import (e.g. `Presentation`
importing `Data`, or any layer importing a package its target does not
declare) is a compile error. The thin `GarminSyncIos` app target wires all
three frameworks together at the composition root
(`GarminSyncIosApp.swift`).

### Home-screen widget

The app ships a widget extension on the Home Screen in two sizes. The small
widget shows the Training Readiness Score; the medium widget shows the app's
double activity goal gauge — active energy on the outer arc and steps on the
inner arc — reusing the app's gauge, goal constants, and number formatters.
The widget reads only the current day's activity from the store shared with
the app: it never falls back to a previous day and never shows a made-up
value when today has no data yet. Readiness is recomputed on device through
the same insights pipeline the app uses, and timelines refresh when a sync
completes.

The database file lives in an App Group container shared by the app and the
widget extension instead of the app's private Application Support directory,
so both targets open the same store. The move involved no data migration:
existing on-device data is not carried over and users re-sync.

### Health stats data

Monitoring records synced from the watch carry cumulative per-day counters
per activity bucket: each record re-states its bucket's running total since
midnight (steps, calories, distance, active time, and similar) rather than
a per-interval value. The store keeps the raw records exactly as the watch
sends them, and one shared read-time derivation — used by the app, the
home-screen widget, and the graph series so they cannot diverge — interprets
them:

- Values at a timestamp are combined across activity buckets.
- A derived value of zero means no data: it is never plotted or counted,
  so charts show gaps instead of zero bars.
- Daily totals are the day's maximum (latest) cumulative value — never a
  sum of the day's records.
- Graph ranges follow the cumulative semantics: the day range plots the
  rising cumulative curve, week and month plot daily bars of day totals,
  and the year plots monthly sums of daily totals. Raw cumulative points
  are never summed into any bucket or total.
- Heart rate stays a per-interval metric and is not part of the derivation.

Because the raw records are preserved as sent, the store can be wiped and
re-synced at any time, and a future semantics fix needs no data migration.

### Concurrency model

Each layer runs on its own execution domain so the UI never does background
work:

| Layer | Runs on |
|---|---|
| Presentation (views and view models) | Main actor — the UI thread |
| Bluetooth and the watch packet pipeline | A dedicated serial delegate queue (CoreBluetooth requires serial delegate callbacks); packets are processed one at a time, in arrival order |
| Persistence (SQLiteData) | A dedicated persistence actor with async APIs |
| Heavy computation (parsing, insights, charts) | Background executors, off the main actor |

State reaches the UI through async streams that view models consume in
structured tasks; commands to lower layers are async functions, and small
synchronous shared state is guarded by a mutex. The app requires iOS 18.0
or later — devices on iOS 17 and earlier cannot run it.

### File organization

Each Swift file contains **at most one protocol and its conforming
implementation** — never a collection of unrelated types. Specifically:

- One public type per file (matching the file name), with the license header
  on top in ported `Sources/` package files.
- A use case file contains exactly its protocol (`...UseCaseProtocol`) and
  its struct (`...UseCase`) — nothing else.
- Entity and result types each get their own file (e.g.
  `DeepSleepDebtResult.swift`, `ReadinessScore.swift`), even when they are
  small and conceptually related. Do not group multiple structs or enums
  into a single "models" or "snapshot" file.
- **No duplicate types.** If two types have the same shape, unify them into
  one shared type (e.g. a generic `ChartPoint` for date/value series)
  rather than keeping per-feature copies. Do not copy types into `Entities/`
  per feature.
- **No localization outside the Presentation layer.** Domain and Data
  contain no user-facing strings — no `String(localized:)`, no
  `NSLocalizedString`. Format display text in the Presentation layer. See
  [Localization](architecture/localization.md).
- Extensions go in the file of the type they extend, or in a
  `TypeName+Extension.swift` file when they add behavior across files.
  UI-specific extensions (display formatting, view helpers) belong in the
  `Presentation/` layer, not in `Domain/`.

### Layer organization

**Domain** groups files by feature:

```
Modules/Domain/Source/
  Features/
    Insights/
      Entities/    — feature-specific entities and result types
      UseCases/    — feature use cases (protocol + implementation)
  Entities/        — shared entities used across features
  UseCases/        — shared use cases
  Repositories/    — shared repository protocols
```

Each feature gets its own folder under `Domain/Features/` with `Entities/`
and `UseCases/` subfolders. Shared types that multiple features depend on
stay in the top-level `Entities/`, `UseCases/`, and `Repositories/`
directories.

**Presentation** groups each feature — its screens and their view models —
under `Screens/<Feature>/`, and holds shared concerns in top-level folders:

```
Modules/Presentation/Source/
  Screens/<Feature>/   — SwiftUI views and their view models, one folder
                          per feature area
  Theme/               — design-system tokens (colors, typography, layout
                          metrics) shared by every screen
  Formatters/          — display formatting (dates, durations, numbers)
  Mapping/             — domain values mapped to display-ready labels
  Components/, Common/ — reusable UI components and shared helpers
```

Each view model sits next to the screen it serves. Views stay pure layout:
they render the view model's display state and contain no display logic of
their own.

The app has Dashboard, Insights, and Settings tabs — Scan appears only when no
device is registered, for pairing a watch. The dashboard visualizes synced
health data with sync and connection controls, plus a Live Metrics screen
streaming real-time metrics from the watch. The Insights tab analyzes synced
sleep and activity data on device and surfaces readiness and trend insights.

### Use case principles

Each use case follows the **single responsibility principle**:

- **Does one thing.** A use case performs exactly one action or query.
- **Only `execute()`.** A use case exposes a single public method
  `execute()`. It may take parameters and return a value (optionally
  `async throws`). It has no other public methods or stored properties.
- **Can compose other use cases.** A use case may inject other use cases
  as dependencies, enabling composition (e.g., a `SyncDevice` use case
  that composes `ConnectGarminDevice` and `RequestGarminFileList`).

#### Naming convention

Every use case consists of a **protocol** (the interface) and a **struct**
(the implementation), named as follows:

| Element | Pattern | Example |
|---|---|---|
| Protocol | `<Name>UseCaseProtocol` | `StartScanningUseCaseProtocol` |
| Struct | `<Name>UseCase` | `StartScanningUseCase` |

View models and other consumers depend on the `...UseCaseProtocol`, never
on the concrete `...UseCase` struct. The struct is instantiated only at the
composition root (`GarminSyncIosApp.swift`) or in data-layer services.

Two kinds of use cases exist:

| Kind | Interface | Example |
|---|---|---|
| **Action** | `execute(...)` — may take parameters, may be `async throws` | `StartScanningUseCase`, `ConnectGarminDeviceUseCase`, `RequestGarminFileListUseCase` |
| **Query** | `execute() -> State` — returns a struct of async streams | `ScanStateUseCase`, `DashboardStateUseCase` |

Action use cases take their dependencies (repository, parameters) via
`init` or `execute()`; `execute()` performs the action. Query use cases
return a state struct whose async streams the view model consumes in
structured tasks — they do not perform actions but provide state.

## Test doubles (Sourcery AutoMockable)

Test doubles are generated by [Sourcery](https://github.com/krzysztofzablocki/Sourcery)
from protocols annotated with `// sourcery: AutoMockable`. Do not write
manual stub/mock classes — annotate the protocol and regenerate.

### Setup

Each test bundle generates its own mocks with a dedicated Sourcery config:
the root package's tests use one config, and each app framework that needs
doubles (Domain, Data, Presentation) has its own config writing to that
framework's git-ignored `Tests/Generated/` directory. All configs use the
`Templates/AutoMockable.stencil` template. `make mocks` regenerates every
config; `make configure` runs it before generating the Xcode project.

### Usage

1. Add `// sourcery: AutoMockable` above the protocol declaration.
2. Keep the protocol free of main-actor isolation — state is exposed as
   async streams and commands as async methods.
3. Regenerate with `make mocks` (or run `sourcery` with the framework's
   own config).
4. Use the generated `...Mock` class in tests instead of a manual stub.

Generated mocks are git-ignored — never commit or edit them; regenerate
instead.
