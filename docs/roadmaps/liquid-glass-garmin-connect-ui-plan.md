# Plan: liquid-glass-garmin-connect-ui

UI proposal for the GarminSync iOS app: a complete visual design in Apple's iOS 26 "Liquid Glass" style that mimics the Garmin Connect app's interface and functionality where the app's BLE-synced data allows. This document is PLAN-ONLY: it contains the Liquid Glass design system (R1), ASCII wireframes of every key screen (R2), the Garmin Connect feasibility mapping (R3), and the numbered implementation plan with acceptance criteria. No code is written by this task; the steps below are the contract for the build stage.

Confirmed user decisions:

- D1 (user, confirmed, app-design-overhaul-plan.md): visual style is card-based with colorful metric rings/badges and tinted SF Symbols.
- D2 (user, confirmed, app-design-overhaul-plan.md): when a device is registered, navigation is exactly two tabs — "Summary" and "Settings". When NO device is registered, Scan is the main app page with no tab bar. Standing; not reopened by this proposal.
- D3 (user, confirmed, app-design-overhaul-plan.md): the app-wide accent color is customizable in Settings → Appearance, persisted via @AppStorage ("accentColorPreference"), applied app-wide.
- D4 (user, confirmed, this proposal, interview round 1): the deployment target stays iOS 17.0 (App/project.yml). The Liquid Glass design applies only on iOS 26+ behind `#available(iOS 26.0, *)` checks; iOS 17–25 keep the current design unchanged.
- D5 (user, confirmed, this proposal, interview round 2): the accent-derived gradient backdrop (evolved PageMeshGradient, still reacting to the accent picker) stays on iOS 26+ with Liquid Glass cards floating on top of it.
- D6 (user, confirmed, this proposal, interview round 3): the proposal covers new Garmin My Day-style cards and detail screens for Sleep (score + stage breakdown), Body Battery, Stress, and HRV, backed by the already-persisted SwiftData models through new presentation-layer queries — no new parsers, no cloud.
- D7 (user, confirmed, plan revision request): the Sleep detail screen mimics Apple Health's sleep detail — a D/W/M/6M segmented control at the top; a DAY view with a "TIME ASLEEP" header (e.g. "7 hr 33 min" + the date) and a hypnogram with horizontal Awake / REM / Core / Deep lanes showing colored stage blocks over the night timeline (roughly 9 PM → 6 AM, hour gridlines); WEEK and MONTH views with "AVG. TIME IN BED" and "AVG. TIME ASLEEP" headers, the week date range, one stacked stage bar per day on a time-of-night axis, and a stage-averages list (Average Awake / Average REM / Average Core / Average Deep with durations). "Core" maps to the app's persisted "light" stage. The rest of the screen keeps the Liquid Glass treatment per D4/D5 (glass cards on the accent gradient backdrop on iOS 26+, current design fallback on iOS 17–25).
- D8 (user, confirmed, plan revision request REV2): the Stress detail screen mimics the Garmin Connect stress detail — a header with date navigation (‹ Saturday, March 16 ›); a circular gauge/ring showing the day's overall stress score with a category label (e.g. "44 Overall", orange arc); a short derived summary sentence about restful moments; a 2x2 breakdown grid of durations Rest / Low / Medium / High with colored dots (Garmin ranges: Rest 0-25, Low 26-50, Medium 51-75, High 76-100); and a "Daily Timeline" chart of 24h vertical bars color-coded by range (Rest/Stress/Active/Unmeasurable legend) with activity event markers along the bottom axis. Everything is derivable from the already-persisted StressSample data — no new persistence for stress.
- D9 (user, confirmed, plan revision request REV3): the sync/sample timestamp is a SUBTITLE OF THE SCREEN HEADER TITLE of the full screen, not a per-card label — e.g. the Summary navigation header shows the title "Summary" with a subtitle "Synced Mar 4" (large-title header with subtitle); the per-card "Synced …" / "Sampled …" timestamps on dashboard cards are removed in favor of this single header subtitle; the same pattern applies to other full screens where a sync/sample timestamp is relevant (e.g. Heart Rate detail shows its sample date in the header subtitle).
- D10 (user, confirmed, plan revision request REV4): the Activity card on the Summary screen contains ONLY steps and active calories for the latest day, like Apple Health — the Move/Exercise rings, total calories, floors climbed, and distance are removed from the card and remain visible on the Activity detail screen in the separate D11 cards (the detail screen also gains the D9 header subtitle and the Liquid Glass treatment).
- D11 (user, confirmed, code-review repair; exact user wording: "create seperate ui cards for them"): on the Activity detail screen, create separate UI cards for the metrics removed from the Summary Activity card — the Move/Exercise rings, floors climbed, distance, and total calories — so all synced data remains visible on the detail screen. The Summary card stays steps + active calories only, per D10.

Architect choices (non-user, non-behavioral):

- The Summary tab becomes the Garmin "My Day"-style dashboard; the two-tab structure (D2) is unchanged. Garmin's Challenges, News Feed, Calendar, and card-reordering/Essentials customization are out of scope (see R3 mapping).
- New data access follows the existing pattern: a `// sourcery: AutoMockable` repository protocol in Domain, a use case producing an immutable snapshot, and a `SyncPersistenceService` extension in Data that queries SwiftData (mirroring `SyncPersistenceService+HealthStats.swift`). Detail screens are pure views taking snapshot slices, like the existing `ActivityDetailView`/`HeartRateDetailView` — no new view models.
- Sleep stage events are persisted through a new `SleepStageEvent` SwiftData model added via a new schema version (`PersistenceSchemaV4`) and an updated `PersistenceMigrationPlan`, following the repo's documented stance in `PersistenceMigrationPlan.swift`: only the latest schema version is kept with no migration stages ("users reinstall the app fresh"). No data-migration stages are introduced, and `SleepSession`'s existing duration fields stay unchanged so existing data and the WEEK/MONTH views keep working. Rationale: the user's revision request (D7) explicitly specifies the DAY hypnogram and documents in the same request that it requires persisting per-event stage timestamps, so the scope is settled by the user; the schema mechanics follow the repo's established pattern rather than a new migration policy.
- Stress detail derivations (D8) are computed in the presentation layer from persisted StressSample values only: the day's overall score from the day's samples, the category from the Garmin ranges (Rest 0-25, Low 26-50, Medium 51-75, High 76-100), restful moments as time within the Rest range, unmeasurable time as the gaps between samples, and activity event markers from existing ActivitySample/Workout records where present. No new persistence for stress.
- Header-subtitle pattern (D9) is implemented as a custom large-title header (title + caption subtitle) replacing `.navigationTitle` on screens where a timestamp is relevant; CategoryCardView's timestamp parameter is removed. This changes presentation only — no data behavior.
- All Liquid Glass API usage is guarded by `#available(iOS 26.0, *)`; the iOS 17–25 rendering path is byte-for-byte the current design (D4).
- Glass cards are implemented once in `CardSurface.swift` (the single seam every card already uses); buttons get a shared style helper. No new dependencies.
- New files under App/GarminSyncIos/ follow the App target convention: one public type per file, imports first, no license header.
- The Liquid Glass API list below is authored from iOS 26 SDK knowledge (WWDC25); web research was unavailable in the planning sandbox, so exact API signatures must be verified against the iOS 26 SDK during the build stage. Any signature adjustment stays inside the owning files named here.

## Owning paths
- App/GarminSyncIos/Presentation/Components/CardSurface.swift (glass card on iOS 26+, current card fallback)
- App/GarminSyncIos/Presentation/Components/MetricCardView.swift (inherits glass from CardSurface; badge treatment unchanged)
- App/GarminSyncIos/Presentation/Components/CategoryCardView.swift (inherits glass from CardSurface; timestamp parameter removed per D9)
- App/GarminSyncIos/Presentation/Components/InspectableLineChart.swift (transparent background so the glass card shows through)
- App/GarminSyncIos/Presentation/Components/InspectableBarChart.swift (transparent background so the glass card shows through)
- App/GarminSyncIos/Presentation/Components/PageMeshGradient.swift (kept unchanged — the D5 backdrop on all OS versions)
- App/GarminSyncIos/Presentation/Components/TransparentNavigationBar.swift (kept unchanged — already hides the bar background on iOS 26+)
- App/GarminSyncIos/Presentation/Common/LiquidGlassButtonStyle.swift (new: shared prominent-button style, glassProminent on iOS 26+, borderedProminent fallback)
- App/GarminSyncIos/Presentation/Features/Dashboard/DashboardView.swift (My Day card order incl. new cards; Activity card reduced to steps + active calories per D10; header title + sync-date subtitle per D9; cards without per-card timestamps)
- App/GarminSyncIos/Presentation/Features/Dashboard/DeviceViewModel.swift (loads the new MyDayStats snapshot; gains the injected MyDayStats use case)
- App/GarminSyncIos/GarminSyncIosApp.swift (construction-site wiring: the repo has no DI container — GarminSyncIosApp.init() manually constructs all dependencies, so it constructs the MyDayStats use case from the SyncPersistenceService and injects it into DeviceViewModel)
- App/GarminSyncIos/Presentation/Features/Dashboard/ActivityDetailView.swift (glass restyle via CardSurface; D9 header subtitle per REV4; gains the D11 separate cards: a Move/Exercise rings card reusing ActivityRingsView plus metric cards/rows for floors climbed, distance, and total calories for the latest day, each with a placeholder when data is missing; the four existing charts stay)
- App/GarminSyncIos/Presentation/Components/ActivityRingsView.swift (reused by the new rings card on ActivityDetailView per D11; no longer referenced by DashboardView after D10)
- App/GarminSyncIos/Presentation/Features/Dashboard/HeartRateDetailView.swift (glass restyle via CardSurface; header subtitle with sample date per D9)
- App/GarminSyncIos/Presentation/Features/Dashboard/SleepDetailView.swift (new: Apple Health-style per D7 — D/W/M/6M segmented control, DAY hypnogram, WEEK/MONTH stacked bars + averages)
- App/GarminSyncIos/Presentation/Features/Dashboard/BodyBatteryDetailView.swift (new)
- App/GarminSyncIos/Presentation/Features/Dashboard/StressDetailView.swift (new: Garmin Connect-style per D8 — date navigation, gauge, restful-moments summary, 2x2 breakdown grid, Daily Timeline)
- App/GarminSyncIos/Presentation/Features/Dashboard/HrvDetailView.swift (new)
- App/GarminSyncIos/Presentation/Features/Live/LiveView.swift (glass restyle via CardSurface + button helper)
- App/GarminSyncIos/Presentation/Features/Scan/ScanView.swift (glass restyle via CardSurface + button helper)
- App/GarminSyncIos/Presentation/Features/Settings/SettingsView.swift, DeviceSettingsView.swift, SyncSettingsView.swift, ConnectionSettingsView.swift, AboutSettingsView.swift (glass restyle via CardSurface + button helper; @AppStorage keys unchanged)
- App/GarminSyncIos/Domain/Entities/MyDayStatsSnapshot.swift (new; includes the selected night's stage events and stress series for date navigation)
- App/GarminSyncIos/Domain/Repositories/MyDayStatsRepository.swift (new, // sourcery: AutoMockable; fetches incl. stress samples for a date range and activity records for timeline markers)
- App/GarminSyncIos/Domain/UseCases/MyDayStats.swift (new)
- App/GarminSyncIos/Data/SyncPersistenceService+MyDayStats.swift (new: SwiftData-backed MyDayStatsRepository incl. stage-event and stress-range queries)
- App/GarminSyncIos/Data/SyncPersistenceService.swift (persistSleep additionally persists each FIT sleep stage event)
- Sources/Persistence/SleepStageEvent.swift (new SwiftData model: startDate, endDate, stage, device relationship)
- Sources/Persistence/PersistenceSchemaV4.swift (new versioned schema including SleepStageEvent)
- Sources/Persistence/PersistenceMigrationPlan.swift (updated to the new latest schema, no migration stages)
- App/GarminSyncIosTests/Domain/MyDayStatsTests.swift (new)
- App/GarminSyncIosTests/Presentation/DeviceViewModelTests.swift (updated for the new snapshot)
- App/GarminSyncIosTests/Generated/AutoMockable.generated.swift (regenerated via `make mocks`)
- App/project.yml (unchanged — deployment target stays iOS 17.0 per D4; listed to pin the constraint)

## Plan
1. CardSurface.swift: on iOS 26+, render the card content with `.glassEffect(in: RoundedRectangle(cornerRadius:))` (exact signature verified against the iOS 26 SDK at build time) so every card becomes a translucent Liquid Glass surface floating on the PageMeshGradient backdrop (D5). On iOS 17–25 keep the current systemBackground/secondarySystemBackground card and stroke exactly as today. Because MetricCardView and CategoryCardView both build on CardSurface, they inherit the glass treatment with no per-card changes.
2. LiquidGlassButtonStyle.swift (new, Presentation/Common/): a View extension `prominentGlassButtonStyle()` returning `.buttonStyle(.glassProminent)` on iOS 26+ and `.buttonStyle(.borderedProminent)` otherwise. Apply it at every primary-button call site: DashboardView Sync toolbar and disconnected-card "Open Settings", ScanView Scan/Stop and Reconnect, DeviceSettingsView scan/change/disconnect buttons, SyncSettingsView actions.
3. Tab bar and navigation bars: no structural change. On iOS 26 the TabView bottom bar automatically adopts Liquid Glass; keep the two tabs and their labels/symbols (D2). TransparentNavigationBar.swift already hides the navigation bar background on iOS 26+ while the title and toolbar items keep their automatic glass — keep it unchanged.
4. PageMeshGradient.swift: kept unchanged on all versions (D5). It already extends under the status bar via `.ignoresSafeArea()` at the DashboardView call site and its palette derives from the accent color, so it keeps reacting to Settings → Appearance (D3).
5. InspectableLineChart.swift and InspectableBarChart.swift: make chart backgrounds transparent so the glass card surface shows through; keep all marks, tints, scrub inspection, and accessibility labels. Chart cards inherit glass from CardSurface.
6. Persistence (Sources/Persistence + App Data): add a `SleepStageEvent` SwiftData model (startDate, endDate, stage, device relationship) in Sources/Persistence/SleepStageEvent.swift; add a new versioned schema `PersistenceSchemaV4` (Sources/Persistence/PersistenceSchemaV4.swift) whose models list includes SleepStageEvent; update PersistenceMigrationPlan.swift to the new latest schema with no migration stages, matching the repo's documented stance that only the latest schema version is kept and users reinstall fresh — no data-migration stages are introduced. In App/GarminSyncIos/Data/SyncPersistenceService.swift, `persistSleep` additionally persists each `FitSleepEvent` (already produced by GarminCore's FIT parser) as a `SleepStageEvent` linked to the device, while the existing SleepSession duration aggregation stays unchanged so existing data and the WEEK/MONTH views keep working. No parser changes; no new persistence for stress (D8 derives everything from StressSample).
7. Domain — MyDayStatsSnapshot.swift (new): immutable snapshot with last sleep session (start/end, overallScore, deep/light/rem/awake durations, per-stage scores from the latest SleepAssessmentEntry when present) plus that night's stage events (start/end/stage each); body-battery current level + samples since start of day; stress average + the day's stress samples (the repository also supports an arbitrary date range for the Stress detail's date navigation) + activity records for timeline markers; HRV last-night average + weekly average + baseline range + recent samples. The snapshot also carries the last sync date for the Summary header subtitle (D9).
8. Domain — MyDayStatsRepository.swift (new, `// sourcery: AutoMockable`): protocol with the fetches needed to build the snapshot (latest sleep session + assessment + that night's stage events; body battery samples since a date; stress samples for a date range; activity records for markers; HRV summary + samples since a date), all filtered by deviceId.
9. Domain — MyDayStats.swift (new): use case `execute(deviceId:now:)` building MyDayStatsSnapshot from the repository, mirroring the DashboardHealthStats pattern (calendar-based day boundaries, ascending sorts, nil-safe optionals — missing data stays nil, never fabricated).
10. Data — SyncPersistenceService+MyDayStats.swift (new): extension of SyncPersistenceService conforming to MyDayStatsRepository over SwiftData, mirroring SyncPersistenceService+HealthStats.swift: fetch SleepSession/SleepAssessmentEntry/SleepStageEvent/BodyBatterySample/StressSample/ActivitySample/Workout/HrvSample/HrvSummaryEntry filtered by device and map to domain values. The FIT parser is unchanged — GarminCore already produces FitSleepEvent.
11. DeviceViewModel.swift and GarminSyncIosApp.swift (construction site): DeviceViewModel gains an injected `MyDayStats` use case and loads the snapshot alongside the existing health stats in the same `.task` (or a second task), exposing it as a published property. Because the repo has no DI container, GarminSyncIosApp.init() manually constructs all dependencies: add the construction of the `MyDayStats` use case there — from the same `SyncPersistenceService` instance used for `healthStatsRepository`, following the existing `#if canImport(SwiftData)` / `NullHealthStatsRepository` fallback pattern — and inject it into the `DeviceViewModel` init. `ContentView.swift` and `DashboardHealthStats.swift` need no changes: ContentView only receives and passes view models, and the new use case is a separate new file.
12. DashboardView.swift: reduce the existing Activity card per D10 to a compact card containing ONLY steps and active calories for the latest day (the Move/Exercise rings, total calories, floors climbed, and distance are removed from the card and reappear on the Activity detail screen as the separate D11 cards); keep the Heart Rate and Live Metrics cards; after them add four cards in Garmin My Day spirit — Sleep (score + time asleep), Body Battery (current level), Stress (today's overall score with category), HRV (last-night average with a status label) — each a CategoryCardView pushing its new detail view, each with a "No synced data yet" placeholder card when its data is missing. Replace `.navigationTitle("Summary")` with a custom large-title header showing the title plus a "Synced <date>" subtitle from the last sync date (D9); keep the disconnected card and Sync toolbar unchanged apart from the button style (step 2).
13. CategoryCardView.swift: remove the `timestamp` parameter and its header label (D9) — per-card "Synced …"/"Sampled…" labels move to the screen-header subtitle; update all call sites (DashboardView Activity and Heart Rate cards).
14. New detail views (pure views taking snapshot slices, like ActivityDetailView): SleepDetailView reworked per D7 — a D/W/M/6M segmented control at the top; the DAY view shows a "TIME ASLEEP" header (total asleep duration + the night's date) and a hypnogram with horizontal Awake / REM / Core / Deep lanes, hour gridlines over the night timeline (roughly 9 PM → 6 AM), and colored stage blocks built from the persisted SleepStageEvent timestamps ("Core" maps to the persisted "light" stage); the WEEK view shows "AVG. TIME IN BED" and "AVG. TIME ASLEEP" headers with the week date range, one stacked stage bar per day (Tue–Mon) on a time-of-night axis built from SleepSession durations, and a stage-averages list (Average Awake / Average REM / Average Core / Average Deep with durations); the MONTH view follows the same stacked-bar pattern across days. StressDetailView reworked per D8 — date navigation header (‹ date ›), circular gauge with the day's overall score and category label, restful-moments summary sentence, 2x2 breakdown grid (Rest / Low / Medium / High with colored dots and durations using the Garmin ranges), and a "Daily Timeline" 24h bar chart color-coded by range with a Rest/Stress/Active/Unmeasurable legend and activity event markers along the bottom axis (unmeasurable time = gaps between samples). BodyBatteryDetailView (today's level + 24 h line chart) and HrvDetailView (last-night/weekly averages, baseline band, trend line) are unchanged from the original plan. HeartRateDetailView gets a header subtitle with the sample date (D9). ActivityDetailView additionally gains the D11 separate cards: a Move/Exercise rings card reusing ActivityRingsView (Move = the day's active calories against the daily goal, Exercise = intensive minutes against the daily goal) and metric cards/rows for floors climbed, distance, and total calories for the latest day. Each screen shows a placeholder when its data is empty.
15. Glass restyle pass: LiveView, ScanView, SettingsView and its subpages (Device, Sync, Connection, About), ActivityDetailView (the four existing charts — steps, calories, active calories, intensive minutes — unchanged, plus the new D11 rings card and metric cards for floors climbed, distance, and total calories; gains the D9 header subtitle with the last sync date per REV4), and the new detail views pick up the glass cards and button styles automatically through steps 1–2 and 5 (D4/D5). No layout, logic, or @AppStorage key changes anywhere.
16. Tests: MyDayStatsTests.swift (Domain) with the AutoMockable mock of MyDayStatsRepository — snapshot mapping incl. stage events, stress date-range filtering, activity markers, day-boundary filtering, nil handling for missing samples; Data-layer coverage that persistSleep stores each stage event as a SleepStageEvent while keeping the SleepSession durations; regenerate mocks with `make mocks`; update DeviceViewModelTests.swift for the new snapshot loading. Existing tests keep passing unchanged.
17. Validation: `make mocks` (regenerates the Sourcery test doubles; the Makefile defines no `build`/`test` targets). The build stage then runs `cd App && xcodegen`, `swiftformat --lint .`, and `swiftlint` per AGENTS.md and reports the results. The app-target build and tests are executed through the Xcode MCP tools `mcp_xcode.BuildProject` and `mcp_xcode.RunAllTests` by the orchestrator as deterministic route validation (the build stage itself has no mcp_xcode access, and `xcodebuild` is never used, per AGENTS.md); the Swift package build and tests are executed by the route command stages `~/.vibe/gates/mechanical-gate.sh` (swiftformat + swiftlint + `swift build`) and `~/.vibe/gates/test-gate.sh` (`swift test`). Then manual simulator verification of every wireframe in the R2 section in light and dark appearance on an iOS 26 simulator (glass cards, glass tab bar, glass buttons over the gradient backdrop, incl. the Sleep day hypnogram, week/month stacked bars, the Stress gauge/grid/timeline, and the header subtitles) and on an iOS 17–25 simulator (fallback renders exactly the current design).

## Liquid Glass design system (R1)

Availability strategy (D4): every Liquid Glass API call sits inside `#available(iOS 26.0, *)`. iOS 17–25 renders the current design unchanged — verified by AC3 and the simulator pass in step 17.

- Materials: cards are Liquid Glass via `glassEffect` in `CardSurface.swift` (step 1), floating on the accent-derived PageMeshGradient backdrop (D5). The gradient is what makes the glass refraction visible. Buttons use the shared `prominentGlassButtonStyle()` (step 2). The tab bar and navigation bars adopt the system's automatic iOS 26 glass (step 3) — no custom material code.
- Cards: MetricCardView and CategoryCardView inherit glass from CardSurface; tinted SF Symbol badges, titles, values, and chevrons are unchanged, so the Apple Health-style identity (D1) survives inside the glass surface.
- Charts: InspectableLineChart/InspectableBarChart get transparent backgrounds (step 5) and keep their per-metric tints; they sit inside glass cards.
- Typography: system styles only (.caption/.headline/.title2/.title3 bold); no custom fonts, no new text styles.
- Dark mode: only semantic system colors are used anywhere new; glass materials and the opacity-based gradient palette adapt automatically. AC12 guards against hard-coded light colors.
- API list to verify against the iOS 26 SDK at build time (web research unavailable in the planning sandbox): `View.glassEffect(_:in:)`, `ButtonStyle.glass` / `.glassProminent`, `toolbarBackgroundVisibility(_:for:)` (already used by TransparentNavigationBar), the TabView automatic glass bottom bar. `GlassEffectContainer` is optional and not required by this plan.

## ASCII wireframes (R2)

Layout is identical on iOS 26+ and iOS 17–25 (D4); only the card/button material differs (glass vs. opaque). "glass card" = CardSurface with glassEffect on iOS 26+.

### Summary / My Day — device registered, data synced
```
┌────────────────────────────────────────────┐
│ Summary                            Sync ↻  │  transparent nav bar
│ Synced Mar 4                                  │  header subtitle (D9)
├────────────────────────────────────────────┤
│ ~ accent gradient backdrop (D5) ~          │
│ ┌──────────────────────────────────────┐   │ glass card
│ │ 🔥 Activity                     ›    │   │  (no per-card timestamp, D9)
│ │  Steps 8,432   Active Cal 612        │   │  REV4/D10: card shows only
│ └──────────────────────────────────────┘   │  steps + active calories;
                                             │  rings, total calories, floors,
                                             │  and distance stay on the
                                             │  Activity detail screen
│ ┌──────────────────────────────────────┐   │ glass card
│ │ ♥ Heart Rate    72 bpm           ›   │   │  (no per-card timestamp, D9)
│ └──────────────────────────────────────┘   │
│ ┌──────────────────────────────────────┐   │ glass card
│ │ ≋ Live Metrics  real-time from watch › │   │
│ └──────────────────────────────────────┘   │
│ ┌──────────────────────────────────────┐   │ glass card — NEW (D6)
│ │ ☾ Sleep        score 84          ›   │   │
│ │  deep 1h12m · light 4h05m · rem 1h38m│   │
│ └──────────────────────────────────────┘   │
│ ┌──────────────────────────────────────┐   │ glass card — NEW (D6)
│ │ 🔋 Body Battery  78              ›   │   │
│ └──────────────────────────────────────┘   │
│ ┌──────────────────────────────────────┐   │ glass card — NEW (D6)
│ │ ～ Stress        22 · low         ›  │   │
│ └──────────────────────────────────────┘   │
│ ┌──────────────────────────────────────┐   │ glass card — NEW (D6)
│ │♥♥ HRV           48 ms · balanced  ›  │   │
│ └──────────────────────────────────────┘   │
└────────────────────────────────────────────┘
   [ Summary ]  [ Settings ]   <- two tabs (D2); automatic glass bar on iOS 26+
```

### Summary — registered but watch disconnected
```
┌────────────────────────────────────────────┐
│ Summary                            Sync ↻  │  subtitle "Synced <date>" only when a
├────────────────────────────────────────────┤  last-sync date exists (D9)
│  ~ gradient backdrop ~                     │
│  ┌──────────────────────────────────────┐  │ glass card
│  │          ( figure.run.circle )       │  │
│  │         Watch Not Connected          │  │
│  │  Open Settings to reconnect or sync  │  │
│  │        [ Open Settings ]  glass      │  │ prominent button (step 2)
│  └──────────────────────────────────────┘  │
└────────────────────────────────────────────┘
   [ Summary ]  [ Settings ]
```

### Activity detail — push from the Activity card
```
┌────────────────────────────────────────────┐
│ ‹ Activity                                 │
│ Synced Mar 4                               │  header subtitle (D9, REV4)
├────────────────────────────────────────────┤
│ ┌──────────────────────────────────────┐   │ glass card — D11
│ │ 🔥 Move / Exercise                   │   │ rings card (reuses
│ │   (((o)))  Move 320/350 kcal         │   │ ActivityRingsView)
│ │            Exercise 22/30 min        │   │
│ └──────────────────────────────────────┘   │
│ ┌──────────────────────────────────────┐   │ glass card — D11
│ │ Floors 12   Distance 6.2 km          │   │ metric cards/rows
│ │ Total Calories 2,150                 │   │ for the latest day
│ └──────────────────────────────────────┘   │
│ ┌──────────────────────────────────────┐   │ glass card
│ │ Steps (last 7 days)      ▁▂▅▃▆▂▇     │   │ bar chart, transparent bg
│ └──────────────────────────────────────┘   │
│ ┌──────────────────────────────────────┐   │ glass card
│ │ Calories (last 7 days)   ▂▃▆▄▅▃▆     │   │
│ └──────────────────────────────────────┘   │
│ ┌──────────────────────────────────────┐   │ glass card
│ │ Active Calories (last 7 days)        │   │
│ └──────────────────────────────────────┘   │
│ ┌──────────────────────────────────────┐   │ glass card
│ │ Intensive Minutes (last 7 days)      │   │
│ └──────────────────────────────────────┘   │
└────────────────────────────────────────────┘
```

### Heart Rate detail — push from the Heart Rate card
```
┌────────────────────────────────────────────┐
│ ‹ Heart Rate                               │
│ Sampled Mar 4, 06:58                       │  header subtitle (D9)
├────────────────────────────────────────────┤
│ ┌──────────────────────────────────────┐   │ glass card
│ │ Heart Rate (last 24 h)               │   │
│ │      ╱╲    ╱╲___                     │   │ line chart w/ scrub inspection
│ │  ___╱  ╲__╱                          │   │
│ └──────────────────────────────────────┘   │
└────────────────────────────────────────────┘
```

### Sleep detail — NEW (D6 + D7), push from the Sleep card
Apple Health-style sleep detail with a D/W/M/6M segmented control; glass cards on the accent gradient backdrop on iOS 26+ (D4/D5), current design fallback on iOS 17–25. "Core" = the persisted "light" stage.

DAY view:
```
┌────────────────────────────────────────────┐
│ ‹ Sleep                                    │
├────────────────────────────────────────────┤
│  [ D | W | M | 6M ]      <- segmented ctl  │
│                                            │
│  TIME ASLEEP                               │
│  7 hr 33 min                               │
│  Mon, Mar 3 – Tue, Mar 4                   │
│ ┌──────────────────────────────────────┐   │ glass card — hypnogram
│ │ Awake  ──────────────────────────    │   │ horizontal lanes
│ │ REM    ──████──────█████──████──     │   │ colored stage blocks
│ │ Core   ──████████──██████──████████  │   │ over the night
│ │ Deep   ───███───────████────────     │   │ timeline
│ │       9PM 10PM 11PM 12AM … 6AM       │   │ hour gridlines
│ └──────────────────────────────────────┘   │
└────────────────────────────────────────────┘
```

WEEK view:
```
┌────────────────────────────────────────────┐
│ ‹ Sleep                                    │
├────────────────────────────────────────────┤
│  [ D | W | M | 6M ]      <- segmented ctl  │
│                                            │
│  AVG. TIME IN BED   AVG. TIME ASLEEP       │
│  8 hr 12 min        7 hr 33 min            │
│  Mar 3 – Mar 9 (Tue–Mon)                   │
│ ┌──────────────────────────────────────┐   │ glass card
│ │ 9PM 10PM 11PM 12AM 1AM … 6AM         │   │ time-of-night axis
│ │ Tue ████████░░░░░░░░                 │   │ one stacked stage
│ │ Wed ██████░░░░████░░░░               │   │ bar per day (stage
│ │ Thu ████████░░░░░░░░                 │   │ composition)
│ │ Fri ██░░████░░██░░░░                 │   │
│ │ …                                    │   │
│ └──────────────────────────────────────┘   │
│ ┌──────────────────────────────────────┐   │ glass card
│ │ Average Awake   24 min               │   │ stage averages
│ │ Average REM    1 hr 38 min           │   │
│ │ Average Core   4 hr 05 min           │   │
│ │ Average Deep   1 hr 12 min           │   │
│ └──────────────────────────────────────┘   │
└────────────────────────────────────────────┘
```
MONTH view: same stacked-bar pattern, one bar per day across the month.

### Body Battery detail — NEW (D6), push from the Body Battery card
```
┌────────────────────────────────────────────┐
│ ‹ Body Battery                             │
├────────────────────────────────────────────┤
│ ┌──────────────────────────────────────┐   │ glass card
│ │  🔋 78  now · high today             │   │
│ └──────────────────────────────────────┘   │
│ ┌──────────────────────────────────────┐   │ glass card
│ │ Today (24 h)                         │   │
│ │   100 ┤        ╱╲                   │   │ line chart of
│ │   50  ┤  __╱╲  ╱  ╲___              │   │ BodyBatterySample
│ │    0  └──────────────────────        │   │ levels over time
│ └──────────────────────────────────────┘   │
└────────────────────────────────────────────┘
```

### Stress detail — NEW (D6 + D8), push from the Stress card
Garmin Connect-style stress detail; glass cards on the accent gradient backdrop on iOS 26+ (D4/D5), current design fallback on iOS 17–25. All values derivable from persisted StressSample — no new persistence.
```
┌────────────────────────────────────────────┐
│ ‹ Stress                                   │
│  ‹ Saturday, March 16 ›      <- date nav   │
├────────────────────────────────────────────┤
│ ┌──────────────────────────────────────┐   │ glass card
│ │        ╭─────╮                       │   │ circular gauge
│ │       │ 44  │  Overall              │   │ orange arc,
│ │        ╰─────╯                       │   │ category label
│ └──────────────────────────────────────┘   │
│ You had almost no restful moments on       │ derived summary
│ this day…                                  │ sentence
│ ┌──────────────────────────────────────┐   │ glass card
│ │ ● Rest    0-25   1h 05m              │   │ 2x2 breakdown
│ │ ● Low    26-50   3h 20m              │   │ grid with
│ │ ● Medium 51-75   2h 10m              │   │ colored dots
│ │ ● High   76-100   0m                 │   │ + durations
│ └──────────────────────────────────────┘   │
│ ┌──────────────────────────────────────┐   │ glass card
│ │ Daily Timeline                       │   │
│ │ ▁▂▅▃▇▂▁▄▆▂▁▃▅▂▁▂▆▃▁▂▅▂▁  (24h bars)│   │ color-coded by
│ │ Rest│Stress│Active│Unmeasurable      │   │ range + legend
│ │  • activity markers along bottom axis│   │
│ └──────────────────────────────────────┘   │
└────────────────────────────────────────────┘
```

### HRV detail — NEW (D6), push from the HRV card
```
┌────────────────────────────────────────────┐
│ ‹ HRV                                      │
├────────────────────────────────────────────┤
│ ┌──────────────────────────────────────┐   │ glass card
│ │  Last night 48 ms · Weekly avg 52 ms │   │
│ │  Status: balanced (within baseline)  │   │
│ └──────────────────────────────────────┘   │
│ ┌──────────────────────────────────────┐   │ glass card
│ │ Trend        baseline band ▁▁▁▁      │   │
│ │   60 ┤        ╱╲___                 │   │ line chart of
│ │   40 ┤__╱                          │   │ HrvSample values over
│ │      └──────────────────────         │   │ the baseline range
│ └──────────────────────────────────────┘   │
└────────────────────────────────────────────┘
```

### Live Metrics — push from the Live Metrics card (session starts on appear)
```
┌────────────────────────────────────────────┐
│ Live Metrics                      [Stop] ■ │ glass prominent button
├────────────────────────────────────────────┤
│ ┌───────────────┐ ┌───────────────┐        │ glass cards
│ │ ♥  72 bpm     │ │ 👣 1,204      │        │ (MetricCardView)
│ │ Heart Rate    │ │ Steps         │        │
│ └───────────────┘ └───────────────┘        │
│ ┌───────────────┐ ┌───────────────┐        │
│ │ 🔥 412 kcal   │ │ 🔋 78         │        │
│ │ Calories      │ │ Body Battery  │        │
│ └───────────────┘ └───────────────┘        │
└────────────────────────────────────────────┘
```

### Scan for Devices — MAIN PAGE when no device is registered (D2), no tab bar
```
┌────────────────────────────────────────────┐
│ Scan for Devices   [Reconnect]      Scan↻  │ glass prominent buttons
├────────────────────────────────────────────┤
│ bluetooth off / scanning / no devices →    │ ContentUnavailableView states
│ ┌──────────────────────────────────────┐   │ glass device card
│ │ ⌚ Fenix 7         UUID 3F2A…  -52 dBm│   │
│ └──────────────────────────────────────┘   │
│ ┌──────────────────────────────────────┐   │ glass device card
│ │ ⌚ Instinct 2      UUID 9C41…  -71 dBm│   │
│ └──────────────────────────────────────┘   │
└────────────────────────────────────────────┘
(no tab bar — D2; on successful connect the app
automatically swaps to the two-tab interface)
```

### Settings
```
┌────────────────────────────────────────────┐
│ Settings                                   │
├────────────────────────────────────────────┤
│ ┌──────────────────────────────────────┐   │ glass card rows, tinted icon badges
│ │ ⌚ Device                             │   │
│ └──────────────────────────────────────┘   │
│ ┌──────────────────────────────────────┐   │
│ │ ↻ Sync                               │   │
│ └──────────────────────────────────────┘   │
│ ┌──────────────────────────────────────┐   │
│ │ ⌇ Connection                         │   │
│ └──────────────────────────────────────┘   │
│ ┌──────────────────────────────────────┐   │
│ │ ⓘ About                              │   │
│ └──────────────────────────────────────┘   │
│ Appearance                                 │
│  ● System Blue   ○ Garmin Blue  ○ Purple  │ accent picker (D3)
└────────────────────────────────────────────┘
   [ Summary ]  [ Settings ]
```

### Device settings — push from Settings → Device
```
┌────────────────────────────────────────────┐
│ ‹ Device                                   │
├────────────────────────────────────────────┤
│ ┌──────────────────────────────────────┐   │ glass card
│ │ ⌚ Fenix 7                            │   │
│ │ UUID 3F2A-…                          │   │
│ │ ● Connected (green)      🔋 82%      │   │
│ │ [ Scan for Devices / Change Device ] │   │ glass prominent buttons
│ │ [ Disconnect ]   [ Forget Device ]   │   │
│ └──────────────────────────────────────┘   │
└────────────────────────────────────────────┘
```

### Sync settings — push from Settings → Sync
```
┌────────────────────────────────────────────┐
│ ‹ Sync                                     │
├────────────────────────────────────────────┤
│  ✓ Connect    ✓ List files    ● Parse     │ pipeline stepper:
│  ○ Export     ○ Done                       │ green check = done,
│  [———————————————●————————]  62%           │ accent = active,
│  Status: parsing sleep…                    │ secondary = pending
│  Discovered files:                          │
│   • 2025_03_04_sleep.fit                    │
│   • 2025_03_04_monitoring.fit               │
│  Last sync: Mar 4, 06:58                    │
└────────────────────────────────────────────┘
```

### Connection settings — push from Settings → Connection
```
┌────────────────────────────────────────────┐
│ ‹ Connection                               │
├────────────────────────────────────────────┤
│  Auto-connect to last device      [ ==O ]  │ toggles keep the
│  Sync on connect                  [ ==O ]  │ @AppStorage keys
└────────────────────────────────────────────┘  "autoConnect"/"syncOnConnect"
```

### About settings — push from Settings → About
```
┌────────────────────────────────────────────┐
│ ‹ About                                    │
├────────────────────────────────────────────┤
│ ┌──────────────────────────────────────┐   │ glass card
│ │ ⓘ GarminSync  1.0 (42)               │   │ tinted info badge row
│ └──────────────────────────────────────┘   │
└────────────────────────────────────────────┘
```

## Garmin Connect feasibility mapping (R3)

Data sources: BLE daily monitoring samples and FIT file sync persist into the SwiftData Persistence layer (ActivitySample, SleepSession, SleepAssessmentEntry, BodyBatterySample, StressSample, HrvSample, HrvSummaryEntry, WeightEntry). The Presentation layer currently surfaces only heart rate and daily activity totals.

| Garmin Connect feature | App data source | Status |
|---|---|---|
| My Day cards: steps, calories, distance, floors, intensity minutes | ActivitySample → DailyActivityTotal (HealthStatsRepository) | Feasible now |
| Heart rate card + 24 h chart | ActivitySample.heartRate | Feasible now |
| Sleep card + Apple Health-style detail (D7): WEEK/MONTH stacked bars + averages | SleepSession (overallScore, deep/light/rem/awake durations) + SleepAssessmentEntry (per-stage scores) | Feasible now via new presentation queries — no new parsers |
| Sleep DAY hypnogram (per-event stage blocks, D7) | GarminCore's FIT parser already produces FitSleepEvent(startDate, endDate, stage); SyncPersistenceService.persistSleep currently aggregates them into durations and discards them | Feasible WITH new persistence: persist events as a new SleepStageEvent SwiftData model via a new schema version (PersistenceSchemaV4, no migration stages per the repo's reinstall-fresh stance) — plan step 6 |
| Body Battery card + timeline | BodyBatterySample (timestamp, level) from monitoring files; live bodyBattery via LiveMetricsService | Feasible now via new presentation queries |
| Stress card + Garmin Connect-style detail (D8): gauge, breakdown grid, Daily Timeline | StressSample (timestamp, value) from monitoring files; activity markers from ActivitySample/Workout; unmeasurable time = gaps between samples | Feasible now via new presentation queries — no new persistence |
| HRV status/trend | HrvSample + HrvSummaryEntry (weeklyAverage, lastNightAverage, baseline ranges) | Feasible now via new presentation queries |
| Weight | WeightEntry (persisted) | Feasible but out of scope — no My Day card planned (architect choice; roadmap candidate) |
| Training Readiness | No persisted model or parser | Not feasible now |
| Challenges, News Feed | Garmin cloud only | Not feasible via BLE |
| Calendar view | Daily activity totals exist | Feasible but deferred — D2 fixes two tabs (architect choice) |
| Reorderable cards / Essentials pinned row / + add-remove | UI-only state, no data needed | Feasible but deferred — v1 uses a static card order (architect choice; roadmap candidate) |

## Acceptance criteria
- AC1 (CardSurface.swift): on iOS 26+ every view built on CardSurface renders as a translucent glass card over the gradient backdrop, and on iOS 17–25 the card keeps the current opaque systemBackground/secondarySystemBackground appearance; if iOS 26+ cards render opaque or the iOS 17–25 fallback changed, unmet.
- AC2 (LiquidGlassButtonStyle.swift and its call sites in DashboardView.swift, ScanView.swift, DeviceSettingsView.swift, SyncSettingsView.swift): every primary button (Sync, Open Settings, Scan/Stop, Reconnect, Change Device, Disconnect) uses the glass prominent style on iOS 26+ and borderedProminent on older systems; if any primary button keeps the old style on iOS 26+ or the fallback style changed, unmet.
- AC3 (App/project.yml and every Liquid Glass call site): the deployment target remains iOS 17.0 and every iOS 26-only API is inside `#available(iOS 26.0, *)`; if the target changed or an unguarded iOS 26 API appears (it fails to compile against the iOS 17 target), unmet.
- AC4 (DashboardView.swift, ActivityDetailView.swift): with a registered device and synced data, the Summary screen shows cards for Activity, Heart Rate, Live Metrics, Sleep, Body Battery, Stress, and HRV; the Summary Activity card contains ONLY steps and active calories for the latest day (no Move/Exercise rings, no total calories, floors climbed, or distance on the Summary card), and the Activity detail screen shows those removed metrics in the separate D11 cards — a Move/Exercise rings card plus metric cards/rows for floors climbed, distance, and total calories for the latest day, each with a placeholder when its data is missing — while its four existing charts remain; if the Summary Activity card shows rings or metrics beyond steps + active calories, or the detail screen lacks the D11 cards while their data exists, unmet (D10 + D11).
- AC5 (SleepDetailView.swift): the D/W/M/6M segmented control switches between the DAY, WEEK, MONTH, and 6M views; the DAY view shows a "TIME ASLEEP" header and a hypnogram with Awake / REM / Core / Deep lanes, hour gridlines, and colored stage blocks built from persisted SleepStageEvent timestamps for the selected night; the WEEK and MONTH views show "AVG. TIME IN BED" / "AVG. TIME ASLEEP" headers, one stacked stage bar per day built from SleepSession durations, and the stage-averages list; if the segmented control does not switch views, the hypnogram shows no stage blocks while persisted events exist for that night, or the week/month bars and averages are missing while durations exist, unmet.
- AC6 (StressDetailView.swift): the date navigation (‹ date ›) changes the displayed day; the circular gauge shows that day's overall stress score with a category label; the restful-moments summary sentence, the 2x2 breakdown grid (Rest 0-25 / Low 26-50 / Medium 51-75 / High 76-100 with durations), and the Daily Timeline 24h bars with range legend and activity markers all reflect the persisted StressSample values for the selected day; if the gauge, grid, or timeline is missing, or any value contradicts the persisted samples for the selected day, unmet.
- AC7 (Sources/Persistence/SleepStageEvent.swift, PersistenceSchemaV4.swift, PersistenceMigrationPlan.swift, App/GarminSyncIos/Data/SyncPersistenceService.swift): sync persists each FIT sleep stage event as a SleepStageEvent linked to the device while SleepSession's duration fields remain unchanged, and the store is created from the new latest schema version with no migration stages; if events are discarded at sync, SleepSession fields change, or the model container fails to create on a fresh install, unmet.
- AC8 (SyncPersistenceService+MyDayStats.swift and the new detail views): every new card and chart value comes only from SwiftData models (SleepSession, SleepAssessmentEntry, SleepStageEvent, StressSample, BodyBatterySample, HrvSample, HrvSummaryEntry, ActivitySample/Workout for timeline markers); if any value is hard-coded or derived from a non-persisted source, unmet.
- AC9 (DashboardView.swift, CategoryCardView.swift, HeartRateDetailView.swift): the Summary header shows the title with a "Synced <date>" subtitle from the last sync date and no per-card "Synced…"/"Sampled…" timestamps remain on the dashboard cards, and the Heart Rate detail header shows its sample date as a subtitle; if a per-card timestamp remains or the header subtitle is missing while a sync/sample date exists, unmet (D9).
- AC10 (ContentView.swift, AppTab.swift): with a device registered the tab bar shows exactly the Summary and Settings tabs, and with no device registered the Scan screen is the main page with no tab bar; if a third tab appears or a tab bar shows in the unregistered state, unmet (D2).
- AC11 (DashboardView.swift, PageMeshGradient.swift): on iOS 26+ the accent-derived gradient backdrop remains behind the Summary content and still reacts when the accent is changed in Settings → Appearance; if the gradient is removed or decoupled from the accent on iOS 26+, unmet (D5).
- AC12 (all new and restyled screens listed in Owning paths): every new or restyled screen uses semantic system colors only; if any screen hard-codes a light-only color, it renders broken in dark mode — unmet.
- AC13 (DashboardView.swift, ContentView.swift, and the new detail views): no Challenges, News Feed, Training Readiness, Calendar, weight, or card-reordering UI appears — the sleep hypnogram via the new SleepStageEvent persistence IS in scope per D7; if any cloud-only or deferred Garmin feature from the R3 mapping is implemented, unmet.
- AC14 (whole change): `make mocks`, `cd App && xcodegen`, `swiftformat --lint .`, and `swiftlint` pass at the build stage; the app-target build and tests pass via `mcp_xcode.BuildProject` and `mcp_xcode.RunAllTests` (orchestrator-executed route validation), and the Swift package build and tests pass via `mechanical-gate.sh` (`swift build`) and `test-gate.sh` (`swift test`); if any of these fail, unmet.

## Tests

MyDayStatsTests.swift (App/GarminSyncIosTests/Domain/, new) tests the MyDayStats use case against the AutoMockable mock of MyDayStatsRepository (regenerated with `make mocks` after adding `// sourcery: AutoMockable` to the protocol): snapshot mapping from repository outputs incl. stage events and stress date ranges, calendar day-boundary filtering, ascending sort order, and nil propagation when samples are missing (no fabricated values). Data-layer tests cover that persistSleep stores each FitSleepEvent as a SleepStageEvent while keeping the SleepSession duration aggregation. DeviceViewModelTests.swift is updated for the new snapshot loading; LiveViewModelTests, ScanViewModelTests, AppTabTests, AppAccentColorTests, and all domain tests keep passing unchanged because no view-model behavior, domain entity, or @AppStorage key changes. There is no SwiftUI view-testing or snapshot infrastructure in the repo, so visual verification is manual on the simulator per plan step 17: every R2 wireframe in light and dark appearance on an iOS 26 simulator (glass cards over the gradient backdrop, glass tab bar, glass buttons, the Sleep day hypnogram and week/month stacked bars, the Stress gauge/grid/timeline, and the header subtitles) and on an iOS 17–25 simulator (fallback renders the current design unchanged). Automated validation for the build stage: `make mocks`, `cd App && xcodegen`, `swiftformat --lint .`, `swiftlint`; the app-target build and tests run through `mcp_xcode.BuildProject` and `mcp_xcode.RunAllTests` (orchestrator-executed route validation), and the Swift package build/tests run through `mechanical-gate.sh` (`swift build`) and `test-gate.sh` (`swift test`).

Notes: no new dependencies; the FIT parser is unchanged (GarminCore already produces FitSleepEvent); the persistence schema gains exactly one new model (SleepStageEvent) through a new schema version with no migration stages, matching the repo's documented reinstall-fresh stance in PersistenceMigrationPlan.swift, and SleepSession's duration fields are unchanged; the stress detail (D8) needs no new persistence — everything derives from StressSample; the header-subtitle pattern (D9) changes presentation only; the new queries read SwiftData models only; no docs/ page changes are required (there are no user-facing documentation pages for these screens, same as the app-design-overhaul plan); the Liquid Glass API signatures must be verified against the iOS 26 SDK at build time because web research was unavailable during planning.
