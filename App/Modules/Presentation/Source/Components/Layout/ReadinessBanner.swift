import SwiftUI
import UIKit

/// The dashboard readiness banner (option D, Q16): the HTML
/// `.opt-banner` gradient hero (16 pt corner radius, 14/16 padding, 12 pt
/// bold top row, 40 pt score, 6 pt progress bar, 11 pt takeaway at 90%
/// opacity) running from a deepened `VitalPalette.ready` teal to
/// `VitalPalette.sleepDeep` indigo, with white text — the "Readiness"
/// label and band word at the top, the score large, a slim progress bar
/// filled to score/100, and the plain-language takeaway. The caller
/// wraps the banner in the `NavigationLink` to the readiness detail.
///
/// With no score yet the banner renders an empty progress bar and
/// "Collecting baseline" in place of the band word and takeaway — no
/// band word, no takeaway line, no fabricated score (AC-R1c).
///
/// White-on-gradient contrast is locked by `ReadinessBannerContrastTests`:
/// the pure `ready` teal cannot hold the small-text floor against white,
/// so the teal stop is darkened in small steps — toward black, which
/// preserves the teal hue, never a hardcoded hex — until white text
/// reaches 4.5:1. Both stops therefore hold the 4.5:1 small-text floor
/// (and with it the 3:1 large-score floor) in both appearances, while
/// the two stops stay far enough apart that the gradient reads as the
/// HTML's teal-to-indigo banner in both light and dark mode.
struct ReadinessBanner: View {
    /// The composite score, or nil while the baseline is incomplete.
    let score: Int?
    /// The band word (Ready/Moderate/Recover), nil without a score.
    let bandWord: String?
    /// The plain-language takeaway, nil without a score.
    let takeaway: String?

    /// The WCAG floor for small white text on the gradient.
    static let smallTextContrastFloor = 4.5
    /// The WCAG floor for the large score.
    static let largeTextContrastFloor = 3.0

    /// The blend step of the teal-stop deepening search.
    private static let blendStep = 0.02

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let stops = Self.gradientStops(for: colorScheme)
        // The HTML `.opt-banner` margins: the score follows the 12 pt
        // top row directly (line-height carries the gap), the progress
        // bar sits 10 px below the score with 8 px to the takeaway.
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(String(localized: "Readiness"))
                    .font(VitalType.pill)
                    .foregroundStyle(.white)
                Spacer()
                if let bandWord {
                    Text(bandWord)
                        .font(VitalType.pill)
                        .foregroundStyle(.white)
                }
            }
            Text(score.map { "\($0)" } ?? "—")
                .font(VitalType.bannerScore.monospacedDigit())
                .foregroundStyle(.white)
                .minimumScaleFactor(0.5)
            progressBar
                .padding(.top, 10)
            if let takeaway {
                Text(takeaway)
                    .font(VitalType.bannerTakeaway)
                    .foregroundStyle(.white.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            } else if score == nil {
                Text(String(localized: "Collecting baseline"))
                    .font(VitalType.bannerTakeaway)
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.top, 8)
            }
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .background(
            LinearGradient(
                colors: stops.map { Color($0) },
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: VitalLayout.bannerRadius))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Readiness"))
        .accessibilityValue(accessibilityValueText)
    }

    /// The slim progress bar filled to score/100; an empty track while
    /// no score exists (AC-R1c) — never a zero-filled fabricated bar.
    private var progressBar: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(.white.opacity(0.25))
                if let score {
                    Rectangle()
                        .fill(.white)
                        .frame(
                            width: geo.size.width
                                * CGFloat(min(max(Double(score) / 100, 0), 1))
                        )
                }
            }
        }
        .frame(height: 6)
        .clipShape(Capsule())
    }

    /// The collapsed VoiceOver value, e.g. "72, Ready" or "Collecting
    /// baseline" while no score exists.
    private var accessibilityValueText: String {
        guard let score else {
            return String(localized: "Collecting baseline")
        }
        var parts = ["\(score)"]
        if let bandWord {
            parts.append(bandWord)
        }
        return parts.joined(separator: ", ")
    }

    /// The banner's gradient stops for a color scheme: the teal stop
    /// darkened by blending `ready` toward black until white text reaches
    /// the small-text contrast floor, then the `sleepDeep` end stop.
    /// Darkening toward black keeps the start stop teal-hued, so the
    /// gradient stays a visible teal-to-indigo banner — blending toward
    /// the indigo end stop instead would pull the two stops together
    /// until the gradient reads as a flat card in dark mode. Both stops
    /// resolve from `VitalPalette` tokens — never hardcoded hexes.
    static func gradientStops(for scheme: ColorScheme) -> [UIColor] {
        let style: UIUserInterfaceStyle = scheme == .dark ? .dark : .light
        let ready = resolved(VitalPalette.ready, style: style)
        let deep = resolved(VitalPalette.sleepDeep, style: style)
        var start = ready
        var fraction = 0.0
        while fraction < 1, whiteContrast(against: start) < Self.smallTextContrastFloor {
            fraction += Self.blendStep
            start = blend(ready, Self.darkeningTarget, fraction: min(fraction, 1))
        }
        return [start, deep]
    }

    /// The luminance floor of the teal-stop darkening search: black,
    /// the neutral darkest point. Blending toward it darkens the teal
    /// without shifting its hue.
    private static let darkeningTarget = UIColor(white: 0, alpha: 1)

    /// Resolves a dynamic palette color for an appearance.
    private static func resolved(_ color: Color, style: UIUserInterfaceStyle) -> UIColor {
        UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
    }

    /// The sRGB components of a resolved color, or nil.
    private static func components(_ color: UIColor) -> (red: Double, green: Double, blue: Double)? {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return nil }
        return (Double(red), Double(green), Double(blue))
    }

    /// Linear sRGB blend of two resolved colors.
    private static func blend(_ from: UIColor, _ to: UIColor, fraction: Double) -> UIColor {
        guard
            let start = components(from),
            let end = components(to) else
        {
            return from
        }
        let red = start.red + (end.red - start.red) * fraction
        let green = start.green + (end.green - start.green) * fraction
        let blue = start.blue + (end.blue - start.blue) * fraction
        return UIColor(red: red, green: green, blue: blue, alpha: 1)
    }

    /// WCAG 2.x contrast of pure white against a resolved color.
    private static func whiteContrast(against color: UIColor) -> Double {
        guard let c = components(color) else { return 0 }
        let value = 0.2126 * linearize(c.red) + 0.7152 * linearize(c.green) + 0.0722 * linearize(c.blue)
        return 1.05 / (value + 0.05)
    }

    /// Linearizes one sRGB channel per the WCAG 2.x definition.
    private static func linearize(_ channel: Double) -> Double {
        channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }
}
