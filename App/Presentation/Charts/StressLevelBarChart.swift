import Charts
import Domain
import SwiftUI
import UIKit

/// The pure stress band-mapping of `StressLevelBarChart` (Q9): a stress
/// value maps to one of the four distinct band tokens, with the
/// within-band intensity rising monotonically with the value. Band
/// edges follow `StressCategoryMapper` (0-25 / 26-50 / 51-75 / 76-100)
/// so the bar color always agrees with the category label; out-of-range
/// values clamp to the nearest band.
enum StressBandColor {
    /// The four stress bands, edges per `StressCategoryMapper`.
    enum Band {
        case one
        case two
        case three
        case four

        /// The band containing `value`, clamped to the nearest band for
        /// out-of-range values.
        static func containing(_ value: Int) -> Band {
            switch value {
            case ...25:
                return .one
            case 26...50:
                return .two
            case 51...75:
                return .three
            default:
                return .four
            }
        }

        /// The band's lower edge (0 / 26 / 51 / 76).
        var lowerBound: Int {
            switch self {
            case .one:
                return 0
            case .two:
                return 26
            case .three:
                return 51
            case .four:
                return 76
            }
        }

        /// The band's upper edge (25 / 50 / 75 / 100).
        var upperBound: Int {
            switch self {
            case .one:
                return 25
            case .two:
                return 50
            case .three:
                return 75
            case .four:
                return 100
            }
        }

        /// The band's full-intensity palette token.
        var color: Color {
            switch self {
            case .one:
                return VitalPalette.stressBand1
            case .two:
                return VitalPalette.stressBand2
            case .three:
                return VitalPalette.stressBand3
            case .four:
                return VitalPalette.stressBand4
            }
        }

        /// The band's small-text-safe (darker in light mode) palette
        /// token — the low anchor of the within-band blend.
        var textColor: Color {
            switch self {
            case .one:
                return VitalPalette.stressBand1Text
            case .two:
                return VitalPalette.stressBand2Text
            case .three:
                return VitalPalette.stressBand3Text
            case .four:
                return VitalPalette.stressBand4Text
            }
        }
    }

    /// The within-band intensity of a value:
    /// `0.55 + 0.45 x (value - bandLower) / (bandUpper - bandLower)`,
    /// so a higher value in a band always renders more intense.
    static func intensity(for value: Int) -> Double {
        let clamped = min(max(value, 0), 100)
        let band = Band.containing(clamped)
        let span = max(band.upperBound - band.lowerBound, 1)
        let fraction = Double(clamped - band.lowerBound) / Double(span)
        return 0.55 + 0.45 * fraction
    }

    /// The bar color of a stress value: the band color blended from its
    /// text-safe variant (low anchor) toward the band color (full
    /// intensity) by the within-band intensity — never toward gray or
    /// another band's color. The blend is dynamic per color scheme; in
    /// dark mode the text-safe variant equals the band color, so dark
    /// bars render at the band color.
    static func color(for value: Int) -> Color {
        blend(
            from: Band.containing(value).textColor,
            to: Band.containing(value).color,
            fraction: intensity(for: value)
        )
    }

    /// Whether a value's bar carries the 1 pt `ink3` hairline
    /// mitigation stroke (the vivid-yellow band-3 exception: the
    /// user-mandated yellow cannot reach 3:1 on the light card).
    static func needsMitigationStroke(for value: Int) -> Bool {
        Band.containing(value) == .three
    }

    /// Blends two dynamic palette colors per color scheme: the
    /// component-wise mix of the light values in light mode and of the
    /// dark values in dark mode.
    private static func blend(from: Color, to: Color, fraction: Double) -> Color {
        let clamped = min(max(fraction, 0), 1)
        let light = mix(rgb(from, style: .light), rgb(to, style: .light), clamped)
        let dark = mix(rgb(from, style: .dark), rgb(to, style: .dark), clamped)
        return Color(
            red: light.red,
            green: light.green,
            blue: light.blue
        )
        .dynamicDark(red: dark.red, green: dark.green, blue: dark.blue)
    }

    /// The sRGB components of a palette color in an appearance.
    private static func rgb(_ color: Color, style: UIUserInterfaceStyle) -> (red: Double, green: Double, blue: Double) {
        let uiColor = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
            return (0, 0, 0)
        }
        return (Double(red), Double(green), Double(blue))
    }

    /// The component-wise mix of two sRGB component triples.
    private static func mix(
        _ from: (red: Double, green: Double, blue: Double),
        _ to: (red: Double, green: Double, blue: Double),
        _ fraction: Double
    ) -> (red: Double, green: Double, blue: Double) {
        (
            from.red + (to.red - from.red) * fraction,
            from.green + (to.green - from.green) * fraction,
            from.blue + (to.blue - from.blue) * fraction
        )
    }
}

/// Builds a dynamic color from explicit light sRGB components resolving
/// to `dark`'s components in dark appearance — the blend counterpart of
/// `VitalPalette`'s dynamic helper.
extension Color {
    fileprivate func dynamicDark(red: Double, green: Double, blue: Double) -> Color {
        let lightUI = UIColor(self)
        let darkUI = UIColor(red: red, green: green, blue: blue, alpha: 1)
        return Color(uiColor: UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? darkUI : lightUI
        })
    }
}

/// The stress chart (Q9: "The stress should not a a line, but a bar
/// chart. each bar should have a color based on how mutch stress."):
/// a Swift Charts bar chart with one bar per stress sample or time
/// bucket, each colored by its value through the four distinct band
/// tokens with within-band intensity. Band-3 bars carry the 1 pt `ink3`
/// mitigation stroke (the user-mandated vivid-yellow exception).
/// Inspectable through the shared `ChartSelectionOverlay`; swipes
/// beyond the 40 pt threshold navigate via `onNavigate`.
struct StressLevelBarChart: View {
    let title: String
    let points: [ChartPoint]
    /// Optional activity markers within the window, drawn as quiet dots.
    var markers: [MyDayStatsSnapshot.ActivityMarker] = []
    /// Day-change callback of a super-threshold horizontal drag.
    var onNavigate: ((ChartNavigationDirection) -> Void)? = nil

    /// The plain bar width; band-3 mitigation bars are 2 pt wider.
    static let barWidth: CGFloat = 3

    var body: some View {
        if points.isEmpty {
            emptyPlaceholder
        } else {
            chart
                .chartInspection(
                    points: points,
                    label: { point in
                        let value = Int(point.value.rounded())
                        return "\(value) \(StressCategoryMapper.label(for: value)) · \(DateFormatters.timeOfDay(point.date))"
                    },
                    onNavigate: onNavigate
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(title)
                .accessibilityValue(
                    ChartAccessibility.chartValue(
                        title: title,
                        values: points.map(\.value),
                        unit: String(localized: "stress")
                    )
                )
        }
    }

    private var chart: some View {
        Chart {
            ForEach(points, id: \.date) { point in
                let value = Int(point.value.rounded())
                if StressBandColor.needsMitigationStroke(for: value) {
                    // The 1 pt ink3 hairline ring around a band-3 bar.
                    BarMark(
                        x: .value("Time", point.date),
                        y: .value("Stress", point.value),
                        width: .fixed(Self.barWidth + 2)
                    )
                    .foregroundStyle(VitalPalette.ink3)
                }
                BarMark(
                    x: .value("Time", point.date),
                    y: .value("Stress", point.value),
                    width: .fixed(Self.barWidth)
                )
                .foregroundStyle(StressBandColor.color(for: value))
            }
            ForEach(markers, id: \.date) { marker in
                PointMark(x: .value("Time", marker.date), y: .value("Top", 100))
                    .foregroundStyle(VitalPalette.ink3)
                    .symbolSize(12)
                    .accessibilityLabel(marker.title)
            }
        }
        .chartYScale(domain: 0...100)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: .dateTime.hour())
                    .font(VitalType.caption)
                    .foregroundStyle(VitalPalette.ink3)
            }
        }
    }

    private var emptyPlaceholder: some View {
        Text("No synced data for this period")
            .font(VitalType.bodyText)
            .foregroundStyle(VitalPalette.ink2)
            .frame(maxWidth: .infinity, minHeight: 60)
    }
}
