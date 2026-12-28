# Insights

The Insights tab analyzes synced data on device and surfaces readiness and
trend insights across sleep, activity, and recovery. Every card compares the
recent past against a baseline built from earlier synced data.

## Input sufficiency

Insights are computed from **daily totals**, not raw records. Activity-based
insights in particular need **daily activity minutes** — moderate and vigorous
active time per day. Whether a synced file carries those minutes depends on
the file type:

- Monitoring records carry daily intensity minutes when the watch reports them.
- Activity/workout imports do not carry them.

A week with too few days of minute data cannot support an activity insight,
so the insight does not fire.

## Honest empty states

The tab never claims a trend it cannot verify:

- It distinguishes "no data to compute from" from "trends genuinely
  balanced": balanced-trends claims appear only when minutes were actually
  recorded.
- Missing input is explained, not hidden — an honest "not enough data" state,
  or an explanatory note in place of a section whose input is absent.
- When minutes are recorded but no threshold is crossed, a section is simply
  absent; nothing is missing, so nothing needs explaining.

## Rule of thumb

Insight computers stay data-driven: missing input means no insight, never a
synthesized one. Explaining the missing input is a presentation concern.
