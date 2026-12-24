import Charts
import Domain
import SwiftUI
import UIKit

/// The pure stress band-mapping of `StressLevelBarChart` (Q9): a stress
/// value maps to one of the four distinct band tokens, with the
/// within-band intensity rising monotonically with the value. Band
/// edges follow `StressCategoryMapper` (0-25 / 26-50 / 51-75 / 76-100)
/// so the bar color always agrees with the category label; out-of-range
/// values clamp to the nearest band. The low anchor of the within-band
/// blend is derived per band and appearance so the band-bottom bars of
/// bands 1, 2 and 4 hold the graphics-contrast floor on `card` in both
/// appearances (plan section 3, AC-P14).
enum StressBandColor {
    /// The WCAG graphics-contrast floor of the band-bottom bars (plan
    /// section 3, AC-P14): bands 1, 2 and 4 keep at least 3:1 against
    /// the `card` surface in both appearances.
    static let graphicsContrastFloor = 3.0

    /// The HTML `#mini-stress` card blend of the pale anchor — kept
    /// wherever it already holds the graphics-contrast floor.
    private static let htmlPaleFraction = 0.45

    /// The step of the pale-anchor floor search (the readiness-banner
    /// precedent).
    private static let anchorStep = 0.02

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

        /// The band's small-text-safe palette token — the deepening
        /// target where the card direction cannot reach the
        /// graphics-contrast floor (the user-fixed light-mode band-2
        /// green, measured 2.79:1).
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

    /// The low anchor of the within-band blend (the HTML `#mini-stress`
    /// pale): the band color blended toward the `card` surface. The
    /// HTML 45% blend is kept wherever the band-bottom bar already
    /// holds the graphics-contrast floor; where it would drop below the
    /// floor (light mode), the card fraction is reduced only as far as
    /// needed — and where even the unblended band token sits below the
    /// floor (the user-fixed light-mode band-2 green), the anchor
    /// deepens toward the band's small-text token instead. Both targets
    /// resolve from `VitalPalette` tokens — never a hardcoded hex — the
    /// same token-derived floor-holding search as the readiness
    /// banner's deepened teal stop. Band 3, exempt from the floor
    /// behind its `ink3` mitigation stroke, keeps the HTML pale
    /// unchanged.
    static func paleColor(for band: Band) -> Color {
        let light = resolvedAnchor(for: band, style: .light)
        let dark = resolvedAnchor(for: band, style: .dark)
        return Color(
            red: light.red,
            green: light.green,
            blue: light.blue
        )
        .dynamicDark(red: dark.red, green: dark.green, blue: dark.blue)
    }

    /// The resolved low anchor of one band in one appearance, derived by
    /// the floor search: the HTML 45% card blend while the band-bottom
    /// bar holds the graphics floor, the card fraction stepped down
    /// otherwise, and — when the unblended band token itself is below
    /// the floor — the band color deepened toward its small-text token
    /// until the floor holds.
    private static func resolvedAnchor(
        for band: Band,
        style: UIUserInterfaceStyle
    ) -> (red: Double, green: Double, blue: Double) {
        let bandRGB = rgb(band.color, style: style)
        let cardRGB = rgb(VitalPalette.card, style: style)

        // The floor is measured on the band-bottom bar — the weakest
        // blend the band renders.
        func bottomContrast(of pale: (red: Double, green: Double, blue: Double)) -> Double {
            contrastRatio(
                luminance(of: mix(pale, bandRGB, intensity(for: band.lowerBound))),
                luminance(of: cardRGB)
            )
        }

        // Band 3 keeps the HTML pale behind its mitigation stroke.
        guard band != .three else {
            return mix(bandRGB, cardRGB, htmlPaleFraction)
        }

        var fraction = htmlPaleFraction
        var pale = mix(bandRGB, cardRGB, fraction)
        while bottomContrast(of: pale) < graphicsContrastFloor, fraction > 0 {
            fraction = max(fraction - anchorStep, 0)
            pale = mix(bandRGB, cardRGB, fraction)
        }
        if bottomContrast(of: pale) < graphicsContrastFloor {
            // The band token itself is below the floor: deepen toward
            // the band's small-text token until the floor holds.
            let textRGB = rgb(band.textColor, style: style)
            var deepening = anchorStep
            pale = mix(bandRGB, textRGB, deepening)
            while bottomContrast(of: pale) < graphicsContrastFloor, deepening < 1 {
                deepening = min(deepening + anchorStep, 1)
                pale = mix(bandRGB, textRGB, deepening)
            }
        }
        return pale
    }

    /// The bar color of a stress value, following the HTML blend: the
    /// pale anchor — the band color blended toward `card`, reduced or
    /// deepened only as far as the graphics floor requires — rising
    /// monotonically with the within-band intensity to the full band
    /// color at the band top (`t = 0.55 + 0.45 x frac`). The blend is
    /// dynamic per color scheme; in dark mode the card is dark, so the
    /// anchor stays readable against it.
    static func color(for value: Int) -> Color {
        let band = Band.containing(value)
        return blend(
            from: paleColor(for: band),
            to: band.color,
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

    /// WCAG 2.x relative luminance of sRGB components.
    private static func luminance(of rgb: (red: Double, green: Double, blue: Double)) -> Double {
        0.2126 * linearize(rgb.red) + 0.7152 * linearize(rgb.green) + 0.0722 * linearize(rgb.blue)
    }

    /// WCAG 2.x contrast ratio between two luminances.
    private static func contrastRatio(_ first: Double, _ second: Double) -> Double {
        let (high, low) = first > second ? (first, second) : (second, first)
        return (high + 0.05) / (low + 0.05)
    }

    /// Linearizes one sRGB channel per the WCAG 2.x definition.
    private static func linearize(_ channel: Double) -> Double {
        channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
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
    /// Compact axis-free mode for the dashboard mini chart (the HTML
    /// `#mini-stress`): bars plus a hairline baseline only, no axis
    /// labels.
    var isCompact = false

    /// The plain bar width; band-3 mitigation bars are 2 pt wider.
    static let barWidth: CGFloat = 3

    /// The compact (dashboard mini) bar width — the HTML `#mini-stress`
    /// geometry: ~8 pt bars over 31 samples with 2 pt effective gaps.
    static let compactBarWidth: CGFloat = 8

    /// The compact (dashboard mini) plot height (the HTML `#mini-stress`
    /// mounts a 64 px viewBox).
    static let compactPlotHeight: CGFloat = 64

    /// The bar corner radius (the HTML `#mini-stress` bars `rx: 2`).
    static let barCornerRadius: CGFloat = 2

    /// The bar width of the current mode.
    private var effectiveBarWidth: CGFloat {
        isCompact ? Self.compactBarWidth : Self.barWidth
    }

    var body: some View {
        if points.isEmpty {
            emptyPlaceholder
        } else {
            inspected(chartWithAxis)
        }
    }

    /// The chart with its x axis: hidden in compact (axis-free dashboard
    /// mini) mode, hour labels otherwise. Compact mode pins the HTML
    /// 64 pt plot height.
    @ViewBuilder
    private var chartWithAxis: some View {
        if isCompact {
            chart
                .chartXAxis(.hidden)
                .frame(height: Self.compactPlotHeight)
        } else {
            chart.chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisValueLabel(format: .dateTime.hour())
                        .font(VitalType.caption)
                        .foregroundStyle(VitalPalette.ink3)
                }
            }
        }
    }

    /// The shared touch inspection and VoiceOver summary of the chart.
    private func inspected(_ content: some View) -> some View {
        content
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

    private var chart: some View {
        Chart {
            ForEach(points, id: \.date) { point in
                let value = Int(point.value.rounded())
                if StressBandColor.needsMitigationStroke(for: value) {
                    // The 1 pt ink3 hairline ring around a band-3 bar.
                    BarMark(
                        x: .value("Time", point.date),
                        y: .value("Stress", point.value),
                        width: .fixed(effectiveBarWidth + 2)
                    )
                    .cornerRadius(Self.barCornerRadius)
                    .foregroundStyle(VitalPalette.ink3)
                }
                BarMark(
                    x: .value("Time", point.date),
                    y: .value("Stress", point.value),
                    width: .fixed(effectiveBarWidth)
                )
                .cornerRadius(Self.barCornerRadius)
                .foregroundStyle(StressBandColor.color(for: value))
            }
            ForEach(markers, id: \.date) { marker in
                PointMark(x: .value("Time", marker.date), y: .value("Top", 100))
                    .foregroundStyle(VitalPalette.ink3)
                    .symbolSize(12)
                    .accessibilityLabel(marker.title)
            }
            if isCompact {
                // The HTML mini chart's hairline baseline.
                RuleMark(y: .value("Baseline", 0))
                    .foregroundStyle(VitalPalette.hairline)
            }
        }
        .chartYScale(domain: 0...100)
        .chartYAxis(.hidden)
    }

    private var emptyPlaceholder: some View {
        Text("No synced data for this period")
            .font(VitalType.bodyText)
            .foregroundStyle(VitalPalette.ink2)
            .frame(maxWidth: .infinity, minHeight: 60)
    }
}
