# Design System — Vital

Concept-level overview of the Vital design system used by the app's UI
(dashboard, detail screens, insights, live metrics, and settings). The sole
visual authority is the HTML mockup `design/health-app-redesign.html` — three
phone frames (dashboard, sleep detail, heart rate detail) plus a spec strip
with the palette, type scale, and design principles.

## HTML-parity principle

The app matches the mockup exactly — palette, typography, card composition,
spacing, and chart styling — rather than treating it as loose inspiration.
When a mocked element conflicts with a hard rule (accessibility or data
honesty), the rule wins and the divergence is recorded as a deliberate
deviation (see below).

Screens the mockup does not show keep their existing behavior but share the
same design language: the palette, the card grammar, the chart styling, and
the shared date-navigation and back rows.

## Palette roles

Every color is a dynamic token with explicit light and dark values, so
appearance switching is automatic. The hex values are locked by a WCAG
contrast audit in the theme tests: changing a value without re-measuring
fails those tests.

| Role family | Carries |
|---|---|
| Bases | Page background, opaque card surfaces, quiet chip/track fills, hairline borders and dividers |
| Inks (three tiers) | Primary, secondary (takeaways, labels), and tertiary (units, captions) text |
| Metric accents | One accent per metric (heart, sleep, stress, body battery, activity, HRV, readiness) for charts, rings, badges, and large text |
| Text-safe accent variants | Small text in an accent color |
| Stress bands | The four stress-level bands in stress charts and band words |

Contrast rules:

- Text-safe tokens carry small text (≥ 4.5:1 against the card).
- Accents that are the sole visual carrier of a data mark reach ≥ 3:1
  against the card in both appearances.
- A few mockup-fixed accents measure below 3:1 and are regression-locked
  rather than silently changed; the vivid stress-band yellow additionally
  renders with a mitigation stroke.
- White text over the gradient readiness banner holds locked floors
  (≥ 4.5:1 small text, ≥ 3:1 large score).

## Typography

System fonts only (SF Pro) — the mockup's explicit choice. No custom font
is bundled or referenced in the app or its widget. Every text style is a
system font at the mockup's
point size, scaled with Dynamic Type relative to the matching system text
style, so accessibility sizes grow every style the same way. Data values
render with tabular numerals so digits never shift width.

## Layout and surfaces

- Cards are opaque rounded-corner surfaces, so text never sits on the
  background gradient. They carry a light shadow in light mode only.
- Cards sit 14 pt apart; page content uses a shared inset.
- The page background is a neutral base with a soft static mesh-gradient
  wash; the mesh is purely decorative and hidden from assistive tech.
- Mocked detail screens hide the native navigation bar in favor of an
  in-content back row; the swipe-back gesture is preserved.

## Card grammar

Metric cards follow one composition, top to bottom:

1. **Head** — metric label, big value with unit, status badge.
2. **Chart** — a compact, axis-free mini chart on the dashboard; a fully
   labeled, interactive chart on detail screens.
3. **Stat row** (optional) — a hairline-separated row of stat cells inside
   the card, below the chart.
4. **Takeaway** — one plain-language line under the content.

Stat rows always sit inside their card, never as a separate block below it.
Charts are interactive on detail screens — drag to inspect a value, swipe to
page between days or windows — and the selection overlays stay silent to
VoiceOver because the chart's accessibility summary already covers them.

## Recorded deviations

| Deviation | Reason |
|---|---|
| The readiness banner's gradient uses a slightly deepened teal stop instead of the raw mockup color | Holds the locked white-text contrast floors on the gradient |
| The sleep hero's third stat shows the honest bedtime-variation value instead of the mockup's unsourced consistency percentage | Data honesty: no value is ever fabricated; missing data renders an em dash |
| Date-navigation buttons render at their compact mockup size but expand to the 44 pt touch-target floor | Accessibility touch-target rule |
| The dashboard keeps two minimal quiet entry rows (Heart Rate, Live Metrics) after its four metric cards | Keeps both screens reachable; the single user-approved parity deviation |

## Accessibility floors

- WCAG contrast values are regression-locked by theme tests in both
  appearances.
- Touch targets never drop below 44 pt, even where the visuals are smaller.
- Charts, gauges, and the readiness banner expose accessibility summaries
  instead of raw chart elements.
