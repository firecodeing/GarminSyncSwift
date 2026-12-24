import Charts
import Domain
import SwiftUI

/// The value-zone mapping of the day heart-rate curve (user amendment:
/// "make the hearth rate graph color the line based on how heigh it
/// is"): a bpm value maps to one of the stress band token family's
/// colors and to its zone name. Zone boundaries 80/100/130 are design
/// constants (consistent with A6), explicitly not a real HR-zone
/// computation.
enum HeartRateZone {
    /// The four heart-rate zones, boundaries 80/100/130 bpm.
    enum Zone {
        case low
        case moderate
        case elevated
        case high

        /// The zone containing `bpm`: low below 80, moderate 80-100,
        /// elevated 100-130, high above 130.
        static func containing(_ bpm: Double) -> Zone {
            switch bpm {
            case ..<80:
                return .low
            case 80..<100:
                return .moderate
            case 100...130:
                return .elevated
            default:
                return .high
            }
        }

        /// The localized zone name.
        var localizedName: String {
            switch self {
            case .low:
                return String(localized: "Low")
            case .moderate:
                return String(localized: "Moderate")
            case .elevated:
                return String(localized: "Elevated")
            case .high:
                return String(localized: "High")
            }
        }
    }

    /// The stroke/annotation color of a bpm value: the stress band token
    /// family (blue below 80, green 80-100, yellow 100-130, red above
    /// 130) with light/dark variants — the hues are identical, so no
    /// new hexes.
    static func color(forBpm bpm: Double) -> Color {
        switch Zone.containing(bpm) {
        case .low:
            return VitalPalette.stressBand1
        case .moderate:
            return VitalPalette.stressBand2
        case .elevated:
            return VitalPalette.stressBand3
        case .high:
            return VitalPalette.stressBand4
        }
    }

    /// The localized zone name of a bpm value.
    static func name(forBpm bpm: Double) -> String {
        Zone.containing(bpm).localizedName
    }
}

/// The minute-by-minute day heart-rate curve: a Catmull-Rom smoothed area
/// chart whose line is stroked with a vertical value-mapped gradient so
/// its color always reflects the bpm at that height (blue below 80,
/// green 80-100, yellow 100-130, red above 130 — design constants), the
/// area fill tinted per zone at low opacity, a fixed labeled reference
/// band for the 100-150 bpm zone (A6), the day's low and peak marked
/// with bold point annotations in their zone's color, and time axis
/// labels. Inspectable through the shared `ChartSelectionOverlay` (the
/// tooltip reports value + zone name + time); a super-threshold
/// horizontal drag navigates to the previous/next day. Missing data
/// shows the shared no-data placeholder.
struct HrDayCurveChart: View {
    /// The fixed heart-rate zone band of the day curve (design constant).
    static let zoneBand: ClosedRange<Double> = 100...150

    let title: String
    let points: [ChartPoint]
    /// Day-change callback of a super-threshold horizontal drag.
    var onNavigate: ((ChartNavigationDirection) -> Void)? = nil

    var body: some View {
        if points.isEmpty {
            emptyPlaceholder
        } else {
            chart
                .chartInspection(
                    points: points,
                    label: { point in
                        let bpm = Int(point.value.rounded())
                        return "\(bpm) bpm \(HeartRateZone.name(forBpm: point.value)) · \(DateFormatters.timeOfDay(point.date))"
                    },
                    onNavigate: onNavigate
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(title)
                .accessibilityValue(
                    ChartAccessibility.chartValue(
                        title: title,
                        values: points.map(\.value),
                        unit: "bpm"
                    )
                )
        }
    }

    private var chart: some View {
        Chart {
            RectangleMark(
                xStart: .value("Start", points.first?.date ?? Date()),
                xEnd: .value("End", points.last?.date ?? Date()),
                yStart: .value("Zone Lower", Self.zoneBand.lowerBound),
                yEnd: .value("Zone Upper", Self.zoneBand.upperBound)
            )
            .foregroundStyle(VitalPalette.ink3.opacity(0.08))
            AreaPlot(
                points,
                x: .value("Time", \.date),
                yStart: .value("Heart Rate", \.value),
                yEnd: .value("Baseline", 0)
            )
            .interpolationMethod(.catmullRom)
            .foregroundStyle(zoneFillGradient)
            LinePlot(points, x: .value("Time", \.date), y: .value("Heart Rate", \.value))
                .interpolationMethod(.catmullRom)
                .foregroundStyle(zoneStrokeGradient)
                .lineStyle(StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            zoneLabelMark
            if let extremes {
                PointMark(
                    x: .value("Peak", extremes.max.date),
                    y: .value("Heart Rate", extremes.max.value)
                )
                .foregroundStyle(HeartRateZone.color(forBpm: extremes.max.value))
                .symbolSize(30)
                .annotation(position: .top) {
                    extremeLabel(
                        value: extremes.max.value,
                        word: String(localized: "peak"),
                        color: HeartRateZone.color(forBpm: extremes.max.value)
                    )
                }
                PointMark(
                    x: .value("Low", extremes.min.date),
                    y: .value("Heart Rate", extremes.min.value)
                )
                .foregroundStyle(HeartRateZone.color(forBpm: extremes.min.value))
                .symbolSize(30)
                .annotation(position: .bottom) {
                    extremeLabel(
                        value: extremes.min.value,
                        word: String(localized: "low"),
                        color: HeartRateZone.color(forBpm: extremes.min.value)
                    )
                }
            }
        }
        .chartYScale(domain: yDomain)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: .dateTime.hour())
                    .font(VitalType.caption)
                    .foregroundStyle(VitalPalette.ink3)
            }
        }
    }

    /// The vertical value-mapped stroke gradient: the line's color at any
    /// height reflects the bpm zone at that height of the plot.
    private var zoneStrokeGradient: LinearGradient {
        LinearGradient(
            stops: zoneStops().map {
                .init(color: $0.color, location: $0.fraction)
            },
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// The per-zone area fill at the chart's fill opacity, on the same
    /// vertical mapping as the stroke.
    private var zoneFillGradient: LinearGradient {
        LinearGradient(
            stops: zoneStops().map {
                .init(color: $0.color.opacity(0.25), location: $0.fraction)
            },
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// The zone color gradient stops as (fraction of plot height) pairs
    /// computed from the chart's y domain, so the boundary colors sit at
    /// the heights of the 80/100/130 bpm zone boundaries.
    private func zoneStops() -> [(color: Color, fraction: Double)] {
        let lower = yDomain.lowerBound
        let upper = yDomain.upperBound
        func fraction(of value: Double) -> Double {
            min(max((value - lower) / max(upper - lower, 1), 0), 1)
        }
        return [
            (VitalPalette.stressBand4, fraction(of: 131)),
            (VitalPalette.stressBand3, fraction(of: 130)),
            (VitalPalette.stressBand2, fraction(of: 100)),
            (VitalPalette.stressBand2, fraction(of: 100)),
            (VitalPalette.stressBand1, fraction(of: 80)),
            (VitalPalette.stressBand1, 0),
        ]
    }

    /// The band's range label, anchored at the top-left of the band.
    private var zoneLabelMark: some ChartContent {
        PointMark(
            x: .value("Zone Label", points.first?.date ?? Date()),
            y: .value("Zone Top", Self.zoneBand.upperBound)
        )
        .foregroundStyle(.clear)
        .symbolSize(0)
        .annotation(position: .top, alignment: .leading) {
            Text("\(Int(Self.zoneBand.lowerBound))–\(Int(Self.zoneBand.upperBound))")
                .font(VitalType.caption)
                .monospacedDigit()
                .foregroundStyle(VitalPalette.ink3)
        }
    }

    /// One bold low/peak annotation label in its value's zone color.
    private func extremeLabel(value: Double, word: String, color: Color) -> some View {
        Text("\(NumberFormatters.decimal0(value)) \(word)")
            .font(VitalType.pill)
            .monospacedDigit()
            .foregroundStyle(color)
    }

    /// The day's minimum and maximum samples.
    private var extremes: (min: ChartPoint, max: ChartPoint)? {
        guard
            let minValue = points.map(\.value).min(),
            let maxValue = points.map(\.value).max(),
            let minPoint = points.first(where: { $0.value == minValue }),
            let maxPoint = points.first(where: { $0.value == maxValue }) else
        {
            return nil
        }
        return (min: minPoint, max: maxPoint)
    }

    /// The y domain spans the data with headroom for the low/peak
    /// annotations and the fixed zone band.
    private var yDomain: ClosedRange<Double> {
        let values = points.map(\.value)
        let minValue = min(values.min() ?? 0, Self.zoneBand.lowerBound)
        let maxValue = max(values.max() ?? 0, Self.zoneBand.upperBound)
        let span = max(maxValue - minValue, 20)
        return (minValue - span * 0.15)...(maxValue + span * 0.15)
    }

    private var emptyPlaceholder: some View {
        Text("No synced data for this period")
            .font(VitalType.bodyText)
            .foregroundStyle(VitalPalette.ink2)
            .frame(maxWidth: .infinity, minHeight: 60)
    }
}
