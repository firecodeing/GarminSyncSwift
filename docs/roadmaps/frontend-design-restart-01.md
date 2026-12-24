# Plan — Health-app visual redesign: HTML parity revision

Task `frontend-design-restart-01`, worktree `route/frontend-design-restart-01` at `/Users/buildmachine/.vibe/worktrees/frontend-design-restart-01`, base commit `899510a2dd2575425b176f56b5a35466f6b94ec2`. Design reference (sole visual authority): `design/health-app-redesign.html` — three phone frames (Dashboard, Sleep detail, Heart Rate detail) plus a spec strip with palette, type, and principles.

This revision replaces the previous `# Plan` section wholesale. It applies the user decision "Match HTML closely": exact visual parity with the HTML mockup, including removing divergent cards and range switchers, rather than preserving every current feature. Where earlier plan details conflict with HTML parity, the HTML wins. One user-approved exception is recorded below (minimal dashboard entries). The current source layout is `App/Presentation`, `App/Domain`, `App/Data`, `App/GarminSyncIosTests` — every owning path below uses it; the old `App/GarminSyncIos/...` layout is stale. The uncommitted stage-7 cleanup in the worktree (Field system and font removal) is preserved and built upon, never reverted.

## Confirmed user decisions (this revision)

D-PARITY (verbatim): "Match HTML closely". Exact visual parity with `design/health-app-redesign.html`, including removing divergent cards/range switchers, rather than preserving every current feature. Supersedes conflicting earlier plan details where they prevent HTML parity.

D-ENTRIES (interview answer, verbatim): "Keep dashboard entries" — option (c): keep a minimal dashboard entry for both HeartRateDetailScreen and LiveScreen, accepting a small HTML-parity deviation. Those screens are neither re-homed nor removed.

Supersessions caused by D-PARITY: Q13 (native large-title dashboard header) is superseded — the dashboard renders the HTML composed in-content greeting/date/sync block, and AC-R1d is replaced by AC-P1 below. Q15/Q16 banner geometry is superseded where the HTML differs: the readiness banner uses a 16 pt corner radius and a 40 pt score (HTML `.opt-banner`), not the card radius and 28 pt hero type. The D/W/M/Y range switchers are removed from the two mocked detail screens (Sleep, Heart Rate); their multi-day content folds into permanent cards per the HTML frames.

Preserved decisions (unchanged by this revision): Q5–Q12 and Q14–Q16 in full — the today-only dashboard rule (Q14), the merged concentric `GoalGaugeView` on the `GaugeRingView` ring technique (Q15/Q16 gauge technique), the option-D gradient readiness banner concept (Q16), the mesh layer (Q7), the stress band tokens and band-3 mitigation stroke (Q9, retained as an accessibility mandate), the dark neutral bases (Q11), the bright-teal `ready` accent (Q12), interactive charts with `ChartSelectionOverlay` and 40 pt drag thresholds, HR zone coloring, day navigation on detail screens, and trend window paging. Assumptions A1 (three tabs), A3–A8 stand with two notes: A2 is superseded by D-ENTRIES (the Live Metrics entry becomes a minimal row, not the old quiet card), and A7 stands with a recorded deviation (the sleep hero's third stat cell keeps the honest bedtime-variation value; the mockup's "Consistency 92%" has no data source and is never fabricated).

## Parity scope and recorded deviations

Exact parity targets are the three mocked frames only: Dashboard, Sleep detail, Heart Rate detail. The four unmocked detail screens (Stress, Body Battery, HRV, Activity), the Insights screens, Live, Settings, Scan, and Import keep their current behavior — the HTML is silent on them, so parity cannot require a change there. The shared `DateNavRow` restyle in section 2 applies app-wide because it is one shared component; that is a design-language alignment, not a scope change.

Recorded deviations where the mockup conflicts with a hard constraint (accessibility and data honesty govern):

- Banner gradient: the HTML uses the raw `ready` `#0BA8A0` endpoint, which reaches only ≈2.9:1 against white. `ReadinessBanner` (`App/Presentation/Components/Layout/ReadinessBanner.swift`) keeps the token-derived deepening of the teal stop toward `sleepDeep` — only as far as needed to hold the locked floors (≥ 4.5:1 small white text, ≥ 3:1 large score) in `ReadinessBannerContrastTests`. Geometry (radius 16, score 40 pt) follows the HTML exactly.
- Sleep hero third stat cell: keeps the honest "Bedtime variation ±X min" value (A7, from `SleepDetailScreenViewModel.bedtimeVariationValue` fed by `sleepRegularity`); the mockup's unsourced "Consistency 92%" is never rendered.
- `DateNavRow` (`App/Presentation/Components/Layout/DateNavRow.swift`) buttons are 34 × 32 pt visually per the HTML, with hit areas expanded to ≥ 44 pt so the accessibility touch-target floor holds.
- The dashboard sync toolbar button and the three-tab structure (A1, `App/Presentation/AppTab.swift`) are retained functionality and navigation architecture, not part of the visual parity comparison.
- D-ENTRIES: the dashboard keeps two minimal `DashboardEntryRow`s (section 4) so Heart Rate detail and Live Metrics stay reachable — the single user-approved parity deviation.

Data honesty rule (absolute): no value, percent, band, scale, or sentence is ever fabricated; the mockup's sample numbers are design references, not data sources. Missing data renders em dashes or the existing empty states.

## Owning paths

- `App/Presentation/Theme/VitalLayout.swift` — `sectionGap` 24 → 14, new `bannerRadius = 16`; all other metrics unchanged.
- `App/Presentation/Theme/VitalType.swift` — new styles `bannerScore` (40 pt bold), `bannerTakeaway` (11 pt regular), `navDate` (15 pt bold); all other styles unchanged.
- `App/Presentation/Theme/VitalPalette.swift`, `App/Presentation/Theme/MetricAccent.swift` — unchanged (the palette already matches the HTML spec strip).
- `App/Presentation/Components/Layout/MetricCard.swift` — new `statRow` slot rendered inside the card surface.
- `App/Presentation/Components/Layout/ReadinessBanner.swift` — HTML geometry (radius 16, 40 pt score, 14/16 padding, 12 pt top row, 6 pt bar, 11 pt takeaway).
- `App/Presentation/Components/Layout/DateNavRow.swift` — restyle to the HTML date-nav design.
- `App/Presentation/Components/Layout/DetailNavRow.swift` — new custom nav row for the two mocked detail screens.
- `App/Presentation/Components/Layout/DashboardEntryRow.swift` — new minimal dashboard entry row (D-ENTRIES).
- `App/Presentation/Components/Layout/GoalGaugeView.swift` — center value/caption and legend alignment to the HTML gauge.
- `App/Presentation/Charts/StressLevelBarChart.swift` — within-band blend toward `VitalPalette.card` per the HTML; compact axis-free mode.
- `App/Presentation/Charts/SmoothAreaChart.swift` — compact axis-free mode for dashboard use.
- `App/Presentation/Charts/HrDayCurveChart.swift` — fixed 44–150 y-domain, HTML zone boundaries (High ≥ 130), HTML time labels.
- `App/Presentation/Charts/TrendLineChart.swift` — axis gridline derivation aligned to the HTML trend chart.
- `App/Presentation/Screens/Dashboard/DashboardScreen.swift` + `DashboardScreenViewModel.swift` — dashboard parity (section 4).
- `App/Presentation/Screens/Dashboard/SleepDetail/SleepDetailScreen.swift` + `SleepDetailScreenViewModel.swift` — sleep detail parity (section 5).
- `App/Presentation/Screens/Dashboard/HeartRateDetail/HeartRateDetailScreen.swift` + `HeartRateDetailScreenViewModel.swift` — heart rate detail parity (section 6).
- `App/GarminSyncIosTests/` — all test updates (section 10).
- `App/project.yml` — regenerate with `cd App && xcodegen` after any file add/remove (directory-based sources; no `project.yml` edit).
- `App/Domain/`, `App/Data/` — unchanged; the resting-HR (`RestingHeartRateSnapshot`, `RestingHeartRateStats`) and `sleepRegularity` additions are already implemented and are preserved.

## 1. Design-system deltas

`VitalLayout` (`App/Presentation/Theme/VitalLayout.swift`): `sectionGap` becomes 14 (HTML cards sit 14 pt apart, `.card { margin-bottom: 14px }`); new `bannerRadius = 16` (HTML `.opt-banner { border-radius: 16px }`). Unchanged: `screenInset = 20`, `cardPadding = 16`, `cardRadius = 22`, `cardGap = 14`, `gaugeSize = 118`, `gaugeStroke = 10`, `goalGaugeInnerStroke = 7`.

`VitalType` (`App/Presentation/Theme/VitalType.swift`): new `bannerScore` — 40 pt bold scaling with `.largeTitle` (HTML `.opt-banner-score { font-size: 40px }`), data values apply `.monospacedDigit()` at the call site; new `bannerTakeaway` — 11 pt regular scaling with `.caption2` (HTML banner takeaway 11 px, rendered white at 90% opacity); new `navDate` — 15 pt bold scaling with `.subheadline` (HTML `.date-nav .dn-label`). All styles remain system-font only; `VitalTypeTests` covers the new styles.

`VitalPalette` and `MetricAccent`: no changes — the current tokens already match the HTML `:root` palette (porcelain/ink bases, metric accents, `stressBand1`–`stressBand4`, dark-mode variants).

## 2. Shared components

`MetricCard` (`App/Presentation/Components/Layout/MetricCard.swift`) gains an optional `statRow` slot rendered inside the card surface, below the head/chart/takeaway, with the HTML `.stat-row` grammar: hairline top border inside the card padding, three cells (11 pt semibold `ink3` label, 18 pt bold tabular value, optional unit). The hero cards on the Sleep and Heart Rate detail screens move their `StatRow` inside the card through this slot; the standalone `StatRow` usage outside hero cards is removed there.

`ReadinessBanner` (`App/Presentation/Components/Layout/ReadinessBanner.swift`) geometry per the HTML `.opt-banner`: corner radius `VitalLayout.bannerRadius` (16), padding 14 vertical / 16 horizontal, top row "Readiness" left and band word right both in `VitalType.pill` (12 pt bold) white, score in `VitalType.bannerScore` (40 pt) white, progress bar 6 pt with a white-25% track and white fill, takeaway in `VitalType.bannerTakeaway` white at 90% opacity. Gradient endpoints stay token-derived (`ready` → `sleepDeep`, teal stop deepened only to hold the contrast floors — see recorded deviations). Nil score keeps the empty bar + "Collecting baseline" state (AC-R1c preserved).

`DateNavRow` (`App/Presentation/Components/Layout/DateNavRow.swift`) restyle to the HTML `.date-nav`: previous/next buttons 34 × 32 pt visual (card background, hairline border, 10 pt radius, `ready`-tinted chevron, disabled at 35% opacity at the window edges) with hit areas expanded to ≥ 44 pt; centered date label in `VitalType.navDate` (15 pt bold). Applies wherever `DateNavRow` is used.

`DetailNavRow` (new, `App/Presentation/Components/Layout/DetailNavRow.swift`): the HTML `.navrow` composition for the two mocked detail screens — left: back chevron + localized "Summary" label in `VitalPalette.ready` (15 pt semibold); center: screen title in `VitalType.screenTitle` (24 pt bold); right: optional slot (the Heart Rate live chip). The owning screen hides the native navigation bar (`.navigationBarHidden(true)`) and the row's back affordance pops the stack; the interactive swipe-back gesture is preserved. Used by `SleepDetailScreen` and `HeartRateDetailScreen` only.

`DashboardEntryRow` (new, `App/Presentation/Components/Layout/DashboardEntryRow.swift`, D-ENTRIES): a minimal quiet row — label in `VitalType.metric` (`ink`) with a trailing `chevron.right` in `ink3`, ≥ 44 pt target, no chart, no value, no card surface — wrapped in a `NavigationLink`. Used exactly twice on the dashboard (section 4).

`GoalGaugeView` (`App/Presentation/Components/Layout/GoalGaugeView.swift`) alignment: center value 19 pt bold `ink` with a 9 pt `ink3` unit caption ("kcal"); the caller's legend items use 9 × 9 pt rounded-square dots (radius 3) in `battery`/`energy` with 12 pt semibold `ink2` text (HTML `.goal-legend`). Ring technique and geometry (`gaugeSize` 118, strokes 10/7) unchanged.

`InsightCard` already matches the HTML (3 pt left bar, 9% wash, 14 pt radius) — no change. `SyncChip`, `StatusBadge`, `DistributionRow`, `SleepStageStripView`, `HrvBalanceGauge` match the HTML grammar — no change beyond the usages below.

## 3. Chart alignment

`StressLevelBarChart` (`App/Presentation/Charts/StressLevelBarChart.swift`): within-band color follows the HTML blend — the band color blended 45% toward `VitalPalette.card` at the band bottom, rising monotonically to the full band color at the band top (`t = 0.55 + 0.45 × frac`); bands keep the `stressBand1`–`stressBand4` tokens and edges (0–25 / 26–50 / 51–75 / 76–100); bands 1, 2, 4 keep ≥ 3:1 graphics contrast on `card` in both appearances; band 3 keeps its 1 pt `ink3` mitigation stroke (Q9 mandate). A compact mode renders the dashboard mini chart axis-free (bars + hairline baseline only, per HTML `#mini-stress`).

`SmoothAreaChart` (`App/Presentation/Charts/SmoothAreaChart.swift`): compact mode for the dashboard body-battery mini chart — smoothed line + gradient fill, no axis labels or gridlines (HTML `#mini-battery`).

`HrDayCurveChart` (`App/Presentation/Charts/HrDayCurveChart.swift`): y-domain fixed at 44–150 bpm (HTML `minV = 44, maxV = 150` design constant); zone band 100–150 at `heart` 7% tint; zone coloring per the HTML `zoneFor`: Low < 80 blue (`stressBand1`), Moderate 80–99 green (`stressBand2`), Elevated 100–129 yellow (`stressBand3`), High ≥ 130 red (`stressBand4`) — this supersedes the earlier 130 → yellow boundary; min/max dots with "N low" / "N peak" labels in their zone colors; x time labels 6:00 / 10:00 / 14:00 / 18:00 / 21:00; selection tooltip "N bpm · Zone · HH:mm".

`TrendLineChart` (`App/Presentation/Charts/TrendLineChart.swift`) multi-day axes aligned to the HTML `#hr-trend`: left plot inset for y labels; domain expanded by ±1 unit around the series min/max; 3 labeled y gridlines (low / mid / high) in `ink3` on hairline strokes; dashed average rule above the gridlines; 5 x date labels ("Mon D" format) at start, quarter marks, end; end dot; selection overlay x-mapping accounts for the inset; 30-day window paging via the 40 pt drag threshold, bounded by the oldest persisted sample.

Dashboard mini charts overall: axis-free per the HTML frames — `SleepStageStripView` without time ticks (already the dashboard usage), `StressLevelBarChart` and `SmoothAreaChart` in compact mode, `HrvBalanceGauge` with its caption row (part of the HTML `#hrv-band` design).

## 4. Dashboard — exact parity spec

Owner: `App/Presentation/Screens/Dashboard/DashboardScreen.swift` + `DashboardScreenViewModel.swift`.

Content order top to bottom (VStack spacing `VitalLayout.sectionGap` = 14):

1. Composed greeting block (supersedes Q13/AC-R1d): greeting in `VitalType.hero` (28 pt bold, `ink`), date (`viewModel.todayTitle`) in `VitalType.bodyText` (15 pt, `ink2`), and the `SyncChip` beneath — all three in one in-content block at the top of the scroll content, per HTML `.greet`. The dashboard no longer applies `.navigationTitle`/`.navigationBarTitleDisplayMode(.large)` or any transparent-bar treatment. The sync toolbar button is retained (functionality, not part of the visual comparison).
2. Connection warning card — unchanged behavior, rendered when `connectionWarning` is non-nil.
3. Goal gauge section — `GoalGaugeView` + the two-item legend (section 2 alignment), tappable to `ActivityDetailScreen` (navigation preserved).
4. Readiness banner — `ReadinessBanner` per section 2, tappable to `ReadinessDetailScreen` while a score exists; collecting-baseline state otherwise.
5. Sleep card — label "Sleep", value "7h 42m" style with h/m units, secondary line "Deep sleep 1h 36m" style, badge "84 good" style (score + localized band word), chart slot `SleepStageStripView` mini without ticks, takeaway. → `SleepDetailScreen`.
6. Stress card — label "Stress", value with unit "avg", category badge, chart slot `StressLevelBarChart` compact (axis-free), takeaway. → `StressDetailScreen`.
7. HRV card — label "HRV balance" (aligned from "HRV"), value with unit "ms", status badge, chart slot `HrvBalanceGauge` (with caption row) when a baseline exists, takeaway. → `HrvDetailScreen`.
8. Body Battery card — value with unit "%", drain/charge badge, chart slot `SmoothAreaChart` compact, takeaway. → `BodyBatteryDetailScreen`.
9. `DashboardEntryRow` "Heart Rate" → `HeartRateDetailScreen` (D-ENTRIES minimal entry — the only parity deviation on this screen).
10. `DashboardEntryRow` "Live Metrics" → `LiveScreen` (D-ENTRIES minimal entry).

The former full `heartRateCard` and `liveMetricsCard` (charted MetricCards) are removed. `DashboardScreenViewModel` drops the dashboard-only derivations that become unused (`heartRateValue`, `todaysHeartRatePoints`, and any `lastHeartRate`-only-for-dashboard plumbing); the `liveViewModel` injection stays because the entry row constructs `LiveScreen`. The today-only rule (Q14) governs every remaining dashboard value.

## 5. Sleep detail — exact parity spec

Owner: `App/Presentation/Screens/Dashboard/SleepDetail/SleepDetailScreen.swift` + `SleepDetailScreenViewModel.swift`.

Composition top to bottom (spacing 14):

1. `DetailNavRow` — back "Summary" + centered "Sleep" title (native bar hidden).
2. `DateNavRow` (restyled) — above the hero card, per HTML; window 6 months back, next disabled at today.
3. Hero card — label "Last night" (today) or the selected date's label when navigated (HTML `renderSleep` behavior); value "7h 42m asleep" style; badge "84 good" style; caption line with the night window and in-bed time ("23:12 – 6:54 · in bed 7 h 58 m" style); and the stat row INSIDE the card via the `MetricCard` `statRow` slot: Score / Vs your average / Bedtime variation (honest value per A7, em dash when nil — never the mockup's unsourced 92%).
4. Stages card — "Stages through the night" title, full-width `SleepStageStripView` with time ticks at 44 pt strip height (HTML `#big-stages`), tap-inspection caption, then the four `DistributionRow`s (Deep/Light/REM/Awake with duration + share).
5. "This week" card — permanent card (no longer behind a range switcher): average-asleep value, `StackedStageBars` with the dashed average rule and day letters, weakest-night takeaway.
6. Insight card — `InsightCard` with `sleepRem` accent and the "What this means" lead-in.

Removed from this screen: `VitalRangeSwitcher`, the month/year range content (`monthCard`, `yearCard`, `averagesStatRow` usages), the standalone `StatRow` outside the hero card, and the view model's `selectedRange`-gated loading (the screen loads the selected night plus the week aggregation together; `monthlyBars`-only derivations are removed if unused). Empty states ("No synced data yet") preserved.

## 6. Heart Rate detail — exact parity spec

Owner: `App/Presentation/Screens/Dashboard/HeartRateDetail/HeartRateDetailScreen.swift` + `HeartRateDetailScreenViewModel.swift`.

Composition top to bottom (spacing 14):

1. `DetailNavRow` — back "Summary" + centered "Heart Rate" title + right slot holding the live chip: a plain inline chip (7 pt `heart` pulse dot + "N now" in 12 pt bold `heartText`, no capsule, no border) per HTML `.live-chip`, gated to today's latest persisted sample (A3); omitted when none exists.
2. Resting hero card — label "Resting", value with unit "bpm", delta badge ("Down 3" style), takeaway vs the 30-day average, and the Min/Average/Max stat row INSIDE the card via the `MetricCard` `statRow` slot. Empty → placeholder card ("No synced data yet").
3. `DateNavRow` (restyled) — below the hero card, above the minute card, per HTML; window 30 days back.
4. Minute-by-minute card — head shows the title only ("Today, minute by minute", or "<Weekday, Month D>, minute by minute" when navigated — no big value, per HTML), chart slot `HrDayCurveChart` per section 3 (zone-colored line, fixed 44–150 domain, 100–150 band, min/max annotations, time labels, selection overlay + swipe day navigation), takeaway about the day's peak.
5. Resting trend card — label "Resting trend", value line = the window label ("Last 30 days" or a "Mon D – Mon D" range label), chart slot `TrendLineChart` with axes, average rule, end dot, selection overlay, and window paging per section 3; takeaway on the trend direction.
6. Insight card — `InsightCard` with `heart` accent.

Removed from this screen: `VitalRangeSwitcher`, the week/month/year `rangeContent` cards and their standalone `StatRow`, the separate `liveChipRow`, and the view model's `selectedRange`-gated loading (day + 30-day trend load together; range-only derivations removed if unused). Empty states preserved.

## 7. Preserved behavior

Unmocked screens keep current behavior: Stress, Body Battery, HRV, and Activity detail screens (including their `VitalRangeSwitcher`s and day navigation), all Insights screens, Live, Settings, Scan, Import. Navigation preservation: every dashboard card/row pushes the same detail screen as before; the goal gauge → Activity detail, banner → Readiness detail, sync button, error alert, and connection warning behave as before. Data contracts unchanged: no domain or repository signature changes; `App/Domain` and `App/Data` are untouched by this revision. Mesh layer (`VitalMeshGradient` via `cardPageBackground`), palette, card grammar, gauges, and chart interactivity are preserved unless a section above requires a change.

## 8. Removals summary

- `App/Presentation/Screens/Dashboard/DashboardScreen.swift`: full `heartRateCard` and `liveMetricsCard` → the two `DashboardEntryRow`s; native large-title header → composed greeting block.
- `App/Presentation/Screens/Dashboard/SleepDetail/SleepDetailScreen.swift` and `App/Presentation/Screens/Dashboard/HeartRateDetail/HeartRateDetailScreen.swift`: `VitalRangeSwitcher` usage, range/month/year content, standalone `StatRow`s outside hero cards, separate live-chip row.
- View models: `selectedRange`-gated loading and now-unused derivations on the two detail view models; `heartRateValue` / `todaysHeartRatePoints` on `DashboardScreenViewModel`.
- `App/Presentation/Components/Layout/VitalRangeSwitcher.swift` itself stays in the component library (still used by the four unmocked detail screens).

## 9. Accessibility

Unchanged principles plus the parity specifics: `DateNavRow` buttons keep ≥ 44 pt hit areas despite the 34 × 32 pt visual size; `DetailNavRow` back affordance carries a localized accessibility label and the swipe-back gesture is preserved; the readiness banner keeps its collapsed VoiceOver element and the locked white-on-gradient contrast floors (`ReadinessBannerContrastTests`); all charts keep `ChartAccessibility` summaries and the selection overlay adds no accessibility elements; the mesh stays static and `.accessibilityHidden(true)`; Dynamic Type scaling applies to the new `VitalType` styles relative to their text styles.

## 10. Tests and validation

Framework: Swift Testing in `App/GarminSyncIosTests/`. Build/test only via the Xcode MCP tools per `AGENTS.md` (`mcp_xcode.BuildProject`, `mcp_xcode.RunSomeTests`, `mcp_xcode.RunAllTests`); `swiftformat --lint .` and `swiftlint` must pass; regenerate with `cd App && xcodegen` after file changes.

Known validation blocker (recorded, NOT fixed in this stage): `mcp_xcode.RunAllTests` on the `GarminSyncIosTests` scheme currently fails at link time with a `Persistence` package-product linker error — the test host does not link the `Persistence` package product that the `Data` framework depends on (see the target graph in `AGENTS.md`). This plan does not attempt to fix it. Validation for this revision runs `mcp_xcode.BuildProject` plus the affected suites via `mcp_xcode.RunSomeTests`; the test-gate records the known RunAllTests linker failure separately from regressions and must not silently pass it or fix it out of scope.

Test updates:

- `App/GarminSyncIosTests/Presentation/Theme/VitalTypeTests.swift` — new styles `bannerScore` (40 pt at default size), `bannerTakeaway` (11 pt), `navDate` (15 pt) resolve to system fonts and scale relative to their text styles.
- `App/GarminSyncIosTests/Presentation/Theme/ReadinessBannerContrastTests.swift` — white-text floors still locked against the token-derived gradient; add geometry assertions (`VitalLayout.bannerRadius` = 16, banner score style 40 pt).
- `App/GarminSyncIosTests/Presentation/Charts/StressBandColorTests.swift` — within-band blend now blends toward `VitalPalette.card` (45% at band bottom) with monotonic intensity to the full band color; boundaries 0/25/26/50/51/75/76/100 unchanged; bands 1/2/4 ≥ 3:1 on `card`; band 3 renders with its `ink3` mitigation stroke.
- `App/GarminSyncIosTests/Presentation/Charts/ChartAccessibilityTests.swift` (and any `HrDayCurveChart` zone tests) — zone boundaries updated to the HTML mapping: 79 → blue/Low, 80 → green/Moderate, 100 → yellow/Elevated, 129 → yellow/Elevated, 130 → red/High, 131 → red/High.
- `App/GarminSyncIosTests/Presentation/Screens/Dashboard/DashboardScreenViewModelTests.swift` — greeting block derivations (greeting + `todayTitle` + `lastSyncDate`), goal percentages, deep-sleep line, takeaway nil paths, today-only rule; expectations referencing the removed native-header fallback and the removed HR card derivations are deleted.
- `App/GarminSyncIosTests/Presentation/Screens/Dashboard/SleepDetailScreenViewModelTests.swift` — remove `selectedRange`/month-year expectations; assert the always-present week aggregation (average asleep, weakest-night takeaway) and the hero stat cells including the bedtime-variation nil path.
- `App/GarminSyncIosTests/Presentation/Screens/Dashboard/HeartRateDetailScreenViewModelTests.swift` — remove `selectedRange`/range-card expectations; assert the window label ("Last 30 days" / range label), paging bounds, and per-day loading.
- Existing suites that must stay green: the other detail view-model suites, `InsightsScreenViewModelTests`, domain suites (`MyDayStatsTests`, `RestingHeartRateStatsTests`, `GraphSeriesTests`), mapper and formatter tests.

## 11. Implementation stages (this revision round)

Stage P1 — design-system deltas and shared components (R3): sections 1–3; `cd App && xcodegen`; theme/chart/component tests green.
Stage P2 — dashboard parity (R1): section 4; dashboard VM cleanup; `DashboardScreenViewModelTests` updated.
Stage P3 — sleep detail parity (R2): section 5; sleep VM tests updated.
Stage P4 — heart rate detail parity (R2): section 6; HR VM and zone tests updated.
Each stage is followed by `formatter`, `test-gate`, and `code-review` per the route; `doc-trigger` runs after stage P4.

## 12. Acceptance criteria

- AC-P1 (R1): `App/Presentation/Screens/Dashboard/DashboardScreen.swift` renders the composed in-content greeting block (28 pt greeting, 15 pt date, `SyncChip`) at the top of the scroll content and applies no `.navigationTitle`/large-title or transparent-bar treatment on the dashboard. Failure: the greeting renders as a native navigation title, or the date and sync chip render as a fragmented row separate from the greeting.
- AC-P2 (R1): `App/Presentation/Theme/VitalLayout.swift` sets `sectionGap` to 14 and the dashboard and detail screen VStacks use it, so cards sit 14 pt apart per the HTML. Failure: any in-scope screen renders 24 pt section spacing.
- AC-P3 (R1): `App/Presentation/Components/Layout/ReadinessBanner.swift` renders with corner radius `VitalLayout.bannerRadius` (16), the score in `VitalType.bannerScore` (40 pt), a 12 pt bold top row with label and band word, a 6 pt progress bar, and an 11 pt takeaway. Failure: radius 22, a 28 pt score, or a missing band word or takeaway while a score exists.
- AC-P4 (R1): `App/GarminSyncIosTests/Presentation/Theme/ReadinessBannerContrastTests.swift` still locks white-text contrast (≥ 4.5:1 small, ≥ 3:1 large) against the token-derived `ready`→`sleepDeep` gradient. Failure: the gradient uses the raw unblended `ready` endpoint below the floors, or any hardcoded hex appears in the banner.
- AC-P5 (R1): `DashboardScreen.swift` renders exactly the four HTML cards in order — Sleep, Stress, HRV balance, Body Battery — each a `MetricCard` with value+unit, badge, axis-free mini chart, and takeaway. Failure: an extra charted card renders on the dashboard, a card label or unit diverges from the HTML ("HRV balance", stress unit "avg"), or a card lacks its chart slot or takeaway while data exists.
- AC-P6 (R1, D-ENTRIES): `DashboardScreen.swift` keeps exactly two minimal `DashboardEntryRow`s after the Body Battery card — "Heart Rate" → `HeartRateDetailScreen` and "Live Metrics" → `LiveScreen` — quiet rows without charts or card values. Failure: either screen is unreachable from the dashboard, or an entry renders as a full charted card.
- AC-P7 (R1): the dashboard chart slots in `DashboardScreen.swift` render axis-free — `SleepStageStripView` without ticks, `StressLevelBarChart` and `SmoothAreaChart` in compact mode, `HrvBalanceGauge` with its caption row. Failure: any dashboard mini chart shows axis labels or gridlines.
- AC-P8 (R1): the legend under `GoalGaugeView` in `DashboardScreen.swift` uses 9 × 9 pt rounded-square dots (radius 3) and 12 pt semibold `ink2` text per the HTML `.goal-legend`. Failure: circular dots or caption-size legend text render.
- AC-P9 (R2): `App/Presentation/Screens/Dashboard/SleepDetail/SleepDetailScreen.swift` renders in order: `DetailNavRow`, `DateNavRow`, hero card with the stat row inside the card (Score / Vs your average / Bedtime variation), stages card with ticks and distribution rows, permanent "This week" card, insight card — with no `VitalRangeSwitcher` and no month/year content. Failure: a range switcher or month/year view is present, the stat row sits outside the hero card, or the week card is missing.
- AC-P10 (R2): the sleep hero's third stat cell in `SleepDetailScreen.swift` shows the honest bedtime-variation value from `SleepDetailScreenViewModel.bedtimeVariationValue` (em dash when nil). Failure: a fabricated consistency percentage (e.g. the mockup's 92%) renders.
- AC-P11 (R2): `App/Presentation/Screens/Dashboard/HeartRateDetail/HeartRateDetailScreen.swift` renders: `DetailNavRow` with the plain live chip in the right slot, resting hero card with takeaway and the Min/Average/Max stat row inside the card, `DateNavRow` below the hero, the "Today, minute by minute" card, the "Resting trend" card, and the heart insight card — with no `VitalRangeSwitcher` or range cards. Failure: the live chip renders as a separate capsule row, the stat row sits outside the hero card, the date row sits above the hero card, or a range switcher is present.
- AC-P12 (R2): `App/Presentation/Charts/HrDayCurveChart.swift` colors zones per the HTML mapping (Low < 80 blue, Moderate 80–99 green, Elevated 100–129 yellow, High ≥ 130 red) on a fixed 44–150 y-domain with the 100–150 band. Failure: a boundary value (79/80/100/129/130/131) renders in the wrong zone color, or the domain derives from the data instead of the fixed 44–150.
- AC-P13 (R2/R3): `App/Presentation/Components/Layout/DateNavRow.swift` renders 34 × 32 pt bordered buttons with `ready` chevrons, disabled at 35% opacity at the window edges, a centered 15 pt bold date label, and ≥ 44 pt hit areas; `App/Presentation/Theme/VitalType.swift` resolves `bannerScore`, `bannerTakeaway`, and `navDate` to system fonts. Failure: buttons render at 44 pt visual size without expanded hit areas, the date label renders at 24 pt, or a new style falls back to a custom font.
- AC-P14 (R3): `App/Presentation/Charts/StressLevelBarChart.swift` blends each bar from the band color mixed 45% toward `VitalPalette.card` at the band bottom monotonically up to the full band color at the band top. Failure: intensity is non-monotonic within a band, the blend targets a color other than `card`, bands 1/2/4 drop below 3:1 on `card`, or a band-3 bar renders without its `ink3` mitigation stroke.
- AC-P15 (R3): after `cd App && xcodegen` and a green `mcp_xcode.BuildProject`, no references remain to the removed dashboard cards or the removed range-switcher usage in `App/Presentation/Screens/Dashboard/DashboardScreen.swift`, `SleepDetailScreen.swift`, and `HeartRateDetailScreen.swift`. Failure: a grep for `heartRateCard`, `liveMetricsCard`, or `VitalRangeSwitcher` in those three files returns a match, or the build breaks.
- AC-V1 (all): validation for this revision — `mcp_xcode.BuildProject` green, affected suites via `mcp_xcode.RunSomeTests` green, `swiftformat --lint .` and `swiftlint` exit 0, and the known `mcp_xcode.RunAllTests` `Persistence` linker blocker recorded by the test-gate as a known failure rather than a regression. Failure: any new red test or lint finding, or the linker blocker silently ignored or fixed out of scope.

## 13. Requirement mapping

R1 (dashboard parity): AC-P1 through AC-P8 (+ AC-V1; foundations AC-P13/AC-P14).
R2 (detail screen parity): AC-P9 through AC-P12 (+ AC-P13, AC-V1).
R3 (design system and shared components): AC-P13, AC-P14, AC-P15 (+ AC-P3/AC-P4 banner geometry and contrast, AC-V1).

## 14. Documentation, rollout, compatibility

Documentation: `doc-trigger` evaluates after stage P4; if a design-system page exists under `docs/`, the `document` stage rewrites it at concept level only — palette roles, the card grammar (hero → chart → stats inside the card → takeaway), the HTML-parity principle, and the recorded deviations. No file inventories, symbol names, or wiring are copied into `docs/`.

Rollout: single feature branch `route/frontend-design-restart-01`; no feature flags; the app ships as one change. Rollback: revert the route commit; no persistence or migration changes exist, so rollback is lossless. Compatibility: iOS 18.0 deployment target, iPhone + iPad, light and dark appearances, Dynamic Type and VoiceOver per section 9. Configuration/secrets: none; no new dependencies (Swift Charts and SwiftUI only). Security/privacy: no new data collection or permissions; all derivations run locally over already-persisted samples; localization keys for new strings (the "Summary" back label, entry row labels) go to `App/Presentation/Resources/Localizable.xcstrings` via the existing catalog workflow.
