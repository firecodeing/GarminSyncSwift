# Design System — Field Instrument

Concept-level overview of the Field Instrument design system used by the
SwiftUI app's Field screens (Dashboard, Insights, Live Metrics, Scan, and
their detail pages). Design tokens live in
`App/GarminSyncIos/Presentation/Common/` (`FieldPalette`, `FieldType`,
`FieldLayout`); shared components live in `Presentation/Components/`.

The goal is a clinical-instrument aesthetic: precise typography, a locked
color palette with audited contrast, and content that sits directly on the
page surface instead of inside cards.

## Palette roles (`FieldPalette`)

Every token is a dynamic `Color` with explicit light and dark values, so
appearance switching is automatic. The hex values are locked by the WCAG
contrast audit in `FieldPaletteContrastTests` — changing a hex without
re-measuring fails those tests.

| Token | Role |
|---|---|
| `surface` | App page background, behind all Field screen content |
| `garminBlue` / `garminBlueText` | Garmin brand blue for graphics and large text / small text |
| `red` | Heart Rate and negative status (text-safe in both appearances) |
| `orange` / `orangeText` | Activity accent for graphics and large text / small text |
| `green` | Positive status (HRV, Body Battery) |
| `indigo` | Sleep accent |
| `amber` | Caution status |
| `teal` | Optional HRV differentiation |
| `labelPrimary` / `labelSecondary` | Primary and secondary text colors |

Contrast rule: base tokens (`garminBlue`, `orange`) carry graphics and
large text only (>= 3:1 against `surface`); the `*Text` variants and the
label colors carry small text (>= 4.5:1). When in doubt, use the
text-safe variant.

## Typography principles (`FieldType`)

The app bundles IBM Plex Sans (Regular, Medium, SemiBold) and IBM Plex Mono
(Medium). **All font references live in `FieldType`** — call sites use the
style properties and never reference PostScript font names directly.

- `display` / `title` — screen titles and section headers (Plex Sans
  SemiBold).
- `body` — body text; scales with Dynamic Type.
- `label` — quiet labels; scales with Dynamic Type, call sites apply
  `.tracking(FieldType.labelTracking)`.
- `caption` — secondary text; scales with Dynamic Type.
- `numeric` / `hero` — Plex Mono for metric values. Fixed size: call sites
  apply `.minimumScaleFactor()` so large numbers never clip.

## Layout tokens (`FieldLayout`)

A tight spacing scale (`spacing4`…`spacing32`), the `screenInset` (16) applied
to screen content edges, the `sectionGap` between sections, the `rowMinHeight`
of a metric row, capsule pill metrics, and a fixed chart height.

## Unboxed-content principle

Field screens render **bare content directly on the page surface — no card
surfaces**:

- Pages use the `.fieldPageBackground()` modifier (`FieldPalette.surface`
  behind the content, system scroll content background hidden) instead of
  `systemGroupedBackground`.
- Lists are a `VStack(spacing: 0)` of `MetricRow`s separated by hairline
  dividers (`FieldPalette.labelSecondary.opacity(0.2)`), not stacked cards.
- Tab pages open with `FieldMeshGradient` behind a
  `.transparentNavigationBar()` so the soft palette wash extends under the
  status bar and navigation bar and fades into the surface.
- `CardSurface` (and the retired `MetricCardView`) are deprecated for Field
  screens; `CardSurface` remains only for screens not yet migrated.

## Shared components

- `MetricRow` — icon + title + right-aligned value, with an optional
  navigation destination (chevron) and hairline divider. The icon tint
  defaults to `FieldPalette.garminBlue`; screens with per-metric accents
  (e.g. Live Metrics) pass a `FieldPalette` tint.
- `FieldMeshGradient`, `FieldPageBackground`, `transparentNavigationBar()` —
  the page chrome described above.
- `HeroMetric`, `StatusPill`, `MetricsGrid`, `InspectableLineChart`,
  `InspectableBarChart`, `ChartRangeSwitcher` — the metric and chart
  building blocks of the Field screens.
