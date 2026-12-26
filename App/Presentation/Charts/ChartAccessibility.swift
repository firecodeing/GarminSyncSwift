import Domain
import Foundation

/// Pure functions producing the VoiceOver label and value strings for
/// every Vital chart shape, from the same series the chart draws — so the
/// audible chart always matches the drawn one. No values are fabricated:
/// an empty series yields an em dash.
enum ChartAccessibility {
    /// Min/average/max summary of a series, e.g.
    /// "min 48, average 62, max 76 bpm"; an em dash when the series is
    /// empty.
    static func seriesSummary(_ values: [Double], unit: String) -> String {
        guard
            let min = values.min(),
            let max = values.max() else
        {
            return "—"
        }
        let average = values.reduce(0, +) / Double(values.count)
        return String(
            format: NSLocalizedString(
                "min %@, average %@, max %@ %@",
                comment: "Chart series summary: min, average, max and unit"
            ),
            NumberFormatters.decimal0(min),
            NumberFormatters.decimal1(average),
            NumberFormatters.decimal0(max),
            unit
        )
    }

    /// The VoiceOver value of a single-series chart: the series summary.
    static func chartValue(title: String, values: [Double], unit: String) -> String {
        if values.isEmpty {
            return "—"
        }
        return String(
            format: NSLocalizedString(
                "%@: %@",
                comment: "Chart value: metric title and series summary"
            ),
            title,
            seriesSummary(values, unit: unit)
        )
    }

    /// The VoiceOver value of the weekly stacked sleep bars: the per-stage
    /// totals and the average night, e.g. "deep 9 hr 12 min, light 28 hr
    /// 5 min, REM 12 hr 0 min, awake 1 hr 20 min; average 7 hr 42 min".
    static func stageBarsValue(sessions: [MyDayStatsSnapshot.SleepSession]) -> String {
        guard !sessions.isEmpty else {
            return "—"
        }
        let deep = sessions.reduce(0) { $0 + $1.deepDuration }
        let light = sessions.reduce(0) { $0 + $1.lightDuration }
        let rem = sessions.reduce(0) { $0 + $1.remDuration }
        let awake = sessions.reduce(0) { $0 + $1.awakeDuration }
        return String(
            format: NSLocalizedString(
                "deep %@, light %@, REM %@, awake %@",
                comment: "Weekly sleep stages summary: per-stage durations"
            ),
            DurationFormatters.long(deep),
            DurationFormatters.long(light),
            DurationFormatters.long(rem),
            DurationFormatters.long(awake)
        )
    }

    /// The VoiceOver value of the sleep stage strip: total asleep time and
    /// the per-stage totals of the drawn segments, e.g. "Asleep 7 hr 42
    /// min; deep 1 hr 36 min, light 3 hr 12 min, REM 1 hr 54 min, awake
    /// 21 min".
    static func stageStripValue(segments: [SleepStageStripView.Segment]) -> String {
        guard let total = totalAsleep(segments) else {
            return "—"
        }
        var parts: [String] = [
            String(
                format: NSLocalizedString(
                    "Asleep %@",
                    comment: "Sleep strip summary: total asleep duration"
                ),
                DurationFormatters.long(total)
            ),
        ]
        for stage in SleepStageStripView.Stage.allCases {
            let duration = segments
                .filter { $0.stage == stage }
                .reduce(0) { $0 + $1.end.timeIntervalSince($1.start) }
            guard duration > 0 else {
                continue
            }
            parts.append(
                String(
                    format: NSLocalizedString(
                        "%@ %@",
                        comment: "Sleep strip summary: stage name and duration"
                    ),
                    stage.localizedName,
                    DurationFormatters.long(duration)
                )
            )
        }
        return parts.joined(separator: "; ")
    }

    /// Total non-awake sleep time of a stage strip, or nil when the strip
    /// has no segments.
    static func totalAsleep(_ segments: [SleepStageStripView.Segment]) -> TimeInterval? {
        guard !segments.isEmpty else {
            return nil
        }
        return segments
            .filter { $0.stage != .awake }
            .reduce(0) { $0 + $1.end.timeIntervalSince($1.start) }
    }
}
