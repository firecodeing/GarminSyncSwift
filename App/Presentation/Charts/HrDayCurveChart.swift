import Charts
import Domain
import SwiftUI

/// The value-zone mapping of the day heart-rate curve (user amendment:
/// "make the hearth rate graph color the line based on how heigh it
/// is"): a bpm value maps to one of the stress band token family's
/// colors and to its zone name. Zone boundaries follow the HTML
/// `zoneFor` design constants, explicitly not a real HR-zone
/// computation: Low below 80, Moderate 80-99, Elevated 100-129, High
/// 130 and above.
enum HeartRateZone {
    /// The four heart-rate zones, HTML boundaries 80/100/130 bpm.
    enum Zone {
        case low
        case moderate
        case elevated
        case high

        /// The zone containing `bpm` (HTML `zoneFor`): low below 80,
        /// moderate 80-99, elevated 100-129, high 130 and above.
        static func containing(_ bpm: Double) -> Zone {
            switch bpm {
            case ..<80:
                return .low
            case 80..<100:
                return .moderate
            case 100..<130:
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
    /// family (blue below 80, green 80-99, yellow 100-129, red 130 and
    /// above) with light/dark variants — the hues are identical, so no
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
/// its color always reflects the bpm zone at that height (blue below 80,
/// green 80-99, yellow 100-129, red 130 and above — the HTML `zoneFor`
/// design constants), the area fill tinted per zone at the HTML fill
/// opacities, a fixed reference band for the 100-150 bpm zone at a 7%
/// heart tint (A6), the day's low and peak marked with bold point
/// annotations in their zone's color — both labels above the dot — and
/// the HTML time labels 6:00 / 10:00 / 14:00
/// / 18:00 / 21:00. The y domain is the fixed 44-150 bpm design constant
/// (HTML `minV = 44, maxV = 150`), never derived from the data, and the
/// plot height is the HTML 130 px constant.
/// Inspectable through the shared `ChartSelectionOverlay` (the tooltip
/// reports value + zone name + time); a super-threshold horizontal drag
/// navigates to the previous/next day. Missing data shows the shared
/// no-data placeholder.
struct HrDayCurveChart: View {
    /// The fixed heart-rate zone band of the day curve (design constant).
    static let zoneBand: ClosedRange<Double> = 100...150

    /// The fixed y domain of the day curve (HTML `minV = 44, maxV = 150`
    /// design constant).
    static let yDomain: ClosedRange<Double> = 44...150

    /// The plot height (the HTML `#hr-curve` mounts a 130 px viewBox).
    static let plotHeight: CGFloat = 130

    /// The x domain of the day curve: the full day containing the anchor
    /// point, start-of-day to start-of-the-next-day (the HTML curve maps
    /// the whole day across the full plot width, never auto-fitting the
    /// x axis to the sampled range).
    static func dayDomain(containing anchor: Date) -> ClosedRange<Date> {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: anchor)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? anchor
        return start...max(end, anchor)
    }

    /// The line stroke width (the HTML curve line, `stroke-width:
    /// 2.6`).
    static let lineWidth: CGFloat = 2.6

    /// The per-zone fill opacities of the area under the curve, from
    /// the top zone down (the HTML `hrZoneFill` stops: 0.18 / 0.15 /
    /// 0.12 at the zone tops, fading to 0.03 at the bottom).
    static let zoneFillOpacities = (
        high: 0.18,
        elevated: 0.15,
        moderate: 0.12,
        low: 0.10,
        bottom: 0.03
    )

    let title: String
    let points: [ChartPoint]
    /// Day-change callback of a super-threshold horizontal drag.
    var onNavigate: ((ChartNavigationDirection) -> Void)? = nil

    var body: some View {
        if points.isEmpty {
            emptyPlaceholder
        } else {
            chart
                .frame(height: Self.plotHeight)
                .chartInspection(
                    points: points,
                    label: { point in
                        let bpm = Int(point.value.rounded())
                        return "\(bpm) bpm · \(HeartRateZone.name(forBpm: point.value)) · \(DateFormatters.timeOfDay(point.date))"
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
            .foregroundStyle(VitalPalette.heart.opacity(0.07))
            AreaPlot(
                points,
                x: .value("Time", \.date),
                yStart: .value("Heart Rate", \.value),
                yEnd: .value("Baseline", Self.yDomain.lowerBound)
            )
            .interpolationMethod(.catmullRom)
            .foregroundStyle(zoneFillGradient)
            LinePlot(points, x: .value("Time", \.date), y: .value("Heart Rate", \.value))
                .interpolationMethod(.catmullRom)
                .foregroundStyle(zoneStrokeGradient)
                .lineStyle(StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round, lineJoin: .round))
            if let extremes {
                PointMark(
                    x: .value("Peak", extremes.max.date),
                    y: .value("Heart Rate", extremes.max.value)
                )
                .foregroundStyle(HeartRateZone.color(forBpm: extremes.max.value))
                .symbolSize(36)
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
                .symbolSize(36)
                .annotation(position: .top) {
                    extremeLabel(
                        value: extremes.min.value,
                        word: String(localized: "low"),
                        color: HeartRateZone.color(forBpm: extremes.min.value)
                    )
                }
            }
        }
        .chartYScale(domain: Self.yDomain)
        .chartXScale(domain: Self.dayDomain(containing: points.first?.date ?? Date()))
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: Self.timeAxisLabels(from: points.first?.date)) { axisValue in
                AxisValueLabel {
                    if let date = axisValue.as(Date.self) {
                        Text(Self.timeLabelFormatter.string(from: date))
                            .font(VitalType.chartTick)
                            .monospacedDigit()
                            .foregroundStyle(VitalPalette.ink3)
                    }
                }
            }
        }
    }

    /// The vertical value-mapped stroke gradient: the line's color at any
    /// height reflects the bpm zone at that height of the plot. Gradient
    /// locations are measured from the top of the plot (location 0 =
    /// the 150 bpm top of the fixed domain), matching the HTML
    /// `hrZoneLine` stops.
    private var zoneStrokeGradient: LinearGradient {
        LinearGradient(
            stops: zoneStops().map {
                .init(color: $0.color, location: $0.fraction)
            },
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// The per-zone area fill on the same vertical mapping as the
    /// stroke: each zone's color at its HTML fill opacity (0.18 red /
    /// 0.15 yellow / 0.12 green / 0.10 blue), fading to the near-zero
    /// 0.03 blue at the bottom (the HTML `hrZoneFill` stops).
    private var zoneFillGradient: LinearGradient {
        let opacities = Self.zoneFillOpacities
        let lowTop = fraction(fromTop: 80)
        return LinearGradient(
            stops: [
                .init(color: VitalPalette.stressBand4.opacity(opacities.high), location: 0),
                .init(color: VitalPalette.stressBand4.opacity(opacities.high), location: fraction(fromTop: 130)),
                .init(color: VitalPalette.stressBand3.opacity(opacities.elevated), location: fraction(fromTop: 130)),
                .init(color: VitalPalette.stressBand3.opacity(opacities.elevated), location: fraction(fromTop: 100)),
                .init(color: VitalPalette.stressBand2.opacity(opacities.moderate), location: fraction(fromTop: 100)),
                .init(color: VitalPalette.stressBand2.opacity(opacities.moderate), location: lowTop),
                .init(color: VitalPalette.stressBand1.opacity(opacities.low), location: lowTop),
                .init(color: VitalPalette.stressBand1.opacity(opacities.bottom), location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// The zone color gradient stops as (fraction of plot height from
    /// the top) pairs: red from the top down to the 130 bpm boundary,
    /// then yellow to 100, green to 80, and blue to the bottom — the
    /// HTML `hrZoneLine` zone boundaries on the fixed 44-150 domain.
    private func zoneStops() -> [(color: Color, fraction: Double)] {
        [
            (VitalPalette.stressBand4, 0),
            (VitalPalette.stressBand4, fraction(fromTop: 130)),
            (VitalPalette.stressBand3, fraction(fromTop: 130)),
            (VitalPalette.stressBand3, fraction(fromTop: 100)),
            (VitalPalette.stressBand2, fraction(fromTop: 100)),
            (VitalPalette.stressBand2, fraction(fromTop: 80)),
            (VitalPalette.stressBand1, fraction(fromTop: 80)),
            (VitalPalette.stressBand1, 1),
        ]
    }

    /// A bpm value's fraction of the plot height from the top, on the
    /// fixed 44-150 domain.
    private func fraction(fromTop value: Double) -> Double {
        let span = max(Self.yDomain.upperBound - Self.yDomain.lowerBound, 1)
        return min(max((Self.yDomain.upperBound - value) / span, 0), 1)
    }

    /// One bold low/peak annotation label in its value's zone color,
    /// in the HTML 10 pt bold label style; both labels sit above the
    /// dot (the HTML `dot()` places every label at `p[1] - 7`).
    private func extremeLabel(value: Double, word: String, color: Color) -> some View {
        Text("\(NumberFormatters.decimal0(value)) \(word)")
            .font(VitalType.annotationLabel)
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

    /// The HTML time axis labels 6:00 / 10:00 / 14:00 / 18:00 / 21:00 on
    /// the day of the first plotted point.
    static func timeAxisLabels(from anchor: Date?) -> [Date] {
        guard let anchor else { return [] }
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: anchor)
        return [6, 10, 14, 18, 21].compactMap { hour in
            calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)
        }
    }

    /// The "H:mm" time label format of the HTML axis (e.g. "6:00").
    private static var timeLabelFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = "H:mm"
        return formatter
    }

    private var emptyPlaceholder: some View {
        Text("No synced data for this period")
            .font(VitalType.bodyText)
            .foregroundStyle(VitalPalette.ink2)
            .frame(maxWidth: .infinity, minHeight: 60)
    }
}
