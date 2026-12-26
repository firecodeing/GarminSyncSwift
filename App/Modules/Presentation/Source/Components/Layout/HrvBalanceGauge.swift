import Domain
import SwiftUI

/// The dashboard HRV card's graph (user amendment: "ad a graph to the
/// hvr like", Garmin HRV-status widget reference): a horizontal
/// tricolor band gauge on one continuous ms scale — below-baseline zone
/// in red (`stressBand4`), within-baseline zone in green
/// (`stressBand2`), above-baseline zone in the yellow family
/// (`stressBand3`), left to right — derived from the persisted HRV
/// baseline (the same `baselineBalancedLower`/`baselineBalancedUpper`
/// fields `HrvStatusMapper` uses; no new hexes, the band token family
/// is reused with light/dark variants).
///
/// Scale rule (named): the gauge spans `balancedLower − margin` to
/// `balancedUpper + margin`, where `margin = max(5 ms, 2 × the balanced
/// band width)` — the HTML `#hrv-band` proportions (its 43–49 band sits
/// on a 30–60 scale), keeping the green baseline zone a narrow center
/// band with wide red and yellow flanks whatever the real band width; a marker line + dot sits at the
/// last-night average's position on that scale, clamped to the scale
/// edges when the value falls outside. Below the band: a caption row
/// with a green dot + localized "Baseline X-Y ms" on the left and the
/// localized "X ms last night" readout on the right, both in the HTML
/// 10 pt semibold style. A nil baseline renders nothing —
/// the caller omits the gauge and renders the em-dash paths; a band is
/// never fabricated. Accessibility-collapsed into one element.
struct HrvBalanceGauge: View {
    let baseline: (lower: Double, upper: Double)
    let lastNightAverage: Double?

    /// Band drawing height (the HTML `#hrv-band` `bh = 11`).
    static let bandHeight: CGFloat = 11

    /// The band segment corner radius (the HTML `#hrv-band` `rx: 3`).
    static let bandCornerRadius: CGFloat = 3

    /// The marker line's stroke width (the HTML marker,
    /// `stroke-width: 2` with a round cap), spanning 5 pt beyond the
    /// band on both ends.
    static let markerLineWidth: CGFloat = 2
    static let markerOverhang: CGFloat = 5

    /// Builds the gauge's input from the persisted summary, or nil when
    /// there is no baseline (no gauge is rendered).
    static func baseline(from summary: MyDayStatsSnapshot.HrvSummary?) -> (lower: Double, upper: Double)? {
        guard
            let summary,
            let lower = summary.baselineBalancedLower,
            let upper = summary.baselineBalancedUpper,
            upper > lower else
        {
            return nil
        }
        return (lower, upper)
    }

    /// The scale margin: `max(5 ms, 2 × the balanced band width)` — the
    /// HTML `#hrv-band` scale (30–60 around a 43–49 band) generalized.
    static func margin(baseline: (lower: Double, upper: Double)) -> Double {
        max(5, (baseline.upper - baseline.lower) * 2)
    }

    /// The gauge's full ms scale: `balancedLower − margin` to
    /// `balancedUpper + margin`.
    static func scale(baseline: (lower: Double, upper: Double)) -> ClosedRange<Double> {
        let margin = margin(baseline: baseline)
        return (baseline.lower - margin)...(baseline.upper + margin)
    }

    /// The zone of a value relative to the baseline: below (red),
    /// within (green) or above (yellow).
    enum Zone: Equatable {
        case below
        case balanced
        case above

        /// The zone containing `value` relative to the balanced range.
        static func containing(_ value: Double, baseline: (lower: Double, upper: Double)) -> Zone {
            if value < baseline.lower {
                return .below
            }
            if value > baseline.upper {
                return .above
            }
            return .balanced
        }

        /// The zone's color from the stress band token family.
        var color: Color {
            switch self {
            case .below:
                return VitalPalette.stressBand4
            case .balanced:
                return VitalPalette.stressBand2
            case .above:
                return VitalPalette.stressBand3
            }
        }
    }

    /// The marker's horizontal position as a fraction of the band
    /// width, clamped to the scale edges for out-of-range values.
    static func markerFraction(
        value: Double,
        baseline: (lower: Double, upper: Double)
    ) -> Double {
        let scale = scale(baseline: baseline)
        let span = max(scale.upperBound - scale.lowerBound, 1)
        let fraction = (value - scale.lowerBound) / span
        return min(max(fraction, 0), 1)
    }

    var body: some View {
        let fraction = lastNightAverage.map {
            Self.markerFraction(value: $0, baseline: baseline)
        }
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    band(width: geo.size.width)
                        .frame(height: Self.bandHeight)
                    if let fraction {
                        marker
                            .offset(x: geo.size.width * fraction)
                    }
                }
            }
            .frame(height: Self.bandHeight + 2 * Self.markerOverhang)
            captionRow
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "HRV balance"))
        .accessibilityValue(accessibilityValue)
    }

    /// The tricolor band: red below the balanced range, green within
    /// it, yellow above it, proportional to the scale segments.
    private func band(width: CGFloat) -> some View {
        let scale = Self.scale(baseline: baseline)
        let span = max(scale.upperBound - scale.lowerBound, 1)
        let redWidth = width * CGFloat((baseline.lower - scale.lowerBound) / span)
        let greenWidth = width * CGFloat((baseline.upper - baseline.lower) / span)
        let yellowWidth = width - redWidth - greenWidth
        return HStack(spacing: 0) {
            RoundedRectangle(cornerRadius: Self.bandCornerRadius)
                .fill(Self.Zone.below.color)
                .frame(width: redWidth)
            RoundedRectangle(cornerRadius: Self.bandCornerRadius)
                .fill(Self.Zone.balanced.color)
                .frame(width: greenWidth)
            RoundedRectangle(cornerRadius: Self.bandCornerRadius)
                .fill(Self.Zone.above.color)
                .frame(width: yellowWidth)
        }
    }

    /// The marker (the HTML `#hrv-band` marker): a 2 pt round-cap ink
    /// line spanning 5 pt beyond the band on both ends, with a small
    /// ink dot at the band's vertical center.
    private var marker: some View {
        ZStack {
            Capsule()
                .fill(VitalPalette.ink)
                .frame(
                    width: Self.markerLineWidth,
                    height: Self.bandHeight + 2 * Self.markerOverhang
                )
            Circle()
                .fill(VitalPalette.ink)
                .frame(width: 6.8, height: 6.8)
        }
    }

    /// The caption row: green dot + "Baseline X-Y ms" left, the
    /// last-night readout right — each on one line, never overlapping:
    /// at Dynamic Type sizes wider than the gauge, both labels scale
    /// down (and truncate as a last resort) instead of wrapping over
    /// the band.
    private var captionRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Circle()
                    .fill(Self.Zone.balanced.color)
                    .frame(width: 7, height: 7)
                Text(
                    String(
                        format: NSLocalizedString(
                            "Baseline %d-%d ms",
                            comment: "HRV balance gauge: baseline balanced range"
                        ),
                        Int(baseline.lower.rounded()),
                        Int(baseline.upper.rounded())
                    )
                )
                .font(VitalType.chartTick)
                .monospacedDigit()
                .foregroundStyle(VitalPalette.ink2)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            }
            Spacer(minLength: 8)
            if let lastNightAverage {
                Text(
                    String(
                        format: NSLocalizedString(
                            "%d ms last night",
                            comment: "HRV balance gauge: last-night average readout"
                        ),
                        Int(lastNightAverage.rounded())
                    )
                )
                .font(VitalType.chartTick)
                .monospacedDigit()
                .foregroundStyle(VitalPalette.ink3)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            }
        }
    }

    /// The collapsed VoiceOver value, e.g. "Last night HRV 48 ms,
    /// baseline 45 to 51".
    private var accessibilityValue: String {
        let value = lastNightAverage.map { Int($0.rounded()) } ?? nil
        return String(
            format: NSLocalizedString(
                "Last night HRV %@, baseline %d to %d",
                comment: "HRV balance gauge accessibility value"
            ),
            value.map { "\($0)" } ?? "—",
            Int(baseline.lower.rounded()),
            Int(baseline.upper.rounded())
        )
    }
}
