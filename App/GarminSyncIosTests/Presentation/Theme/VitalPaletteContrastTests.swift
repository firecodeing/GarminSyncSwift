import SwiftUI
import Testing
import UIKit
@testable import Domain
@testable import Presentation

/// WCAG 2.x contrast audit locking the Vital palette values (AC-T1),
/// including the Q11 neutral dark bases, the Q12 bright-teal `ready`
/// and deep-green-teal `hrv` accents, and the Q9 stress band tokens.
///
/// Token roles and their thresholds against `VitalPalette.card` of the
/// same appearance:
/// - text-safe tokens (`ink`, `ink2`, every `*Text` accent and band
///   variant): >= 4.5:1 — they carry small text;
/// - graphics tokens — the accents that draw data-bearing marks as the
///   sole visual carrier of their metric: >= 3:1;
/// - the user- or mockup-fixed accents measured below 3:1 in light mode
///   (`ready` at 2.95, `stressBand2` at 2.79, `stress` 2.66,
///   `sleepRem` 2.79, `battery` 2.58, `awake` 2.54, `sleepLight` 1.56,
///   and the user-mandated vivid-yellow `stressBand3` at 1.41, whose
///   bars carry the 1 pt `ink3` mitigation stroke) are categorical
///   stage fills or strokes whose values are always redundantly
///   summarized by stat rows and VoiceOver values, so WCAG 1.4.11 does
///   not bind them; their exact ratios are locked here so changing any
///   hex without re-measuring fails this suite;
/// - `ink` and `ink2` must also reach 4.5:1 against the worst-case
///   composited `VitalMeshGradient`-over-`porcelain` page background at
///   the mesh's applied intensities in both appearances.
struct VitalPaletteContrastTests {
    /// Small-text-safe tokens audited at 4.5:1.
    private static let textSafeTokens: [(name: String, color: Color)] = [
        ("ink", VitalPalette.ink),
        ("ink2", VitalPalette.ink2),
        ("heartText", VitalPalette.heartText),
        ("stressText", VitalPalette.stressText),
        ("batteryText", VitalPalette.batteryText),
        ("energyText", VitalPalette.energyText),
        ("hrvText", VitalPalette.hrvText),
        ("readyText", VitalPalette.readyText),
        ("sleepRemText", VitalPalette.sleepRemText),
        ("stressBand1Text", VitalPalette.stressBand1Text),
        ("stressBand2Text", VitalPalette.stressBand2Text),
        ("stressBand3Text", VitalPalette.stressBand3Text),
        ("stressBand4Text", VitalPalette.stressBand4Text),
    ]

    /// Graphics tokens audited at 3:1 in both appearances: the accents
    /// that draw data-bearing marks (chart strokes, ring arcs, hero
    /// band, stress bars of bands 1 and 4) as the sole visual carrier.
    private static let graphicsTokens: [(name: String, color: Color)] = [
        ("heart", VitalPalette.heart),
        ("sleepDeep", VitalPalette.sleepDeep),
        ("energy", VitalPalette.energy),
        ("good", VitalPalette.good),
        ("hrv", VitalPalette.hrv),
        ("stressBand1", VitalPalette.stressBand1),
        ("stressBand4", VitalPalette.stressBand4),
    ]

    /// User- or mockup-fixed accents below 3:1 against the light card,
    /// with their measured ratios: categorical stage fills, strokes
    /// whose series are always redundantly summarized, and the
    /// user-mandated vivid-yellow band 3. Regression-locked so a hex
    /// change without re-measuring fails this suite.
    private static let lockedLightAccents: [(name: String, color: Color, measured: Double)] = [
        ("ready", VitalPalette.ready, 2.95),
        ("stressBand2", VitalPalette.stressBand2, 2.79),
        ("sleepRem", VitalPalette.sleepRem, 2.79),
        ("stress", VitalPalette.stress, 2.66),
        ("battery", VitalPalette.battery, 2.58),
        ("awake", VitalPalette.awake, 2.54),
        ("sleepLight", VitalPalette.sleepLight, 1.56),
        ("stressBand3", VitalPalette.stressBand3, 1.41),
    ]

    /// Mockup-fixed stage fills below 3:1 against the dark card, with
    /// their measured ratios.
    private static let lockedDarkAccents: [(name: String, color: Color, measured: Double)] = [
        ("awake", VitalPalette.awake, 2.49),
        ("sleepLight", VitalPalette.sleepLight, 2.22),
    ]

    // MARK: Text-safe tokens

    @Test
    func lightAppearanceTextSafeColorsMeetSmallTextContrast() throws {
        try assertContrast(of: Self.textSafeTokens.map { ($0.name, $0.color) }, style: .light, atLeast: 4.5)
    }

    @Test
    func darkAppearanceTextSafeColorsMeetSmallTextContrast() throws {
        try assertContrast(of: Self.textSafeTokens.map { ($0.name, $0.color) }, style: .dark, atLeast: 4.5)
    }

    // MARK: Graphics tokens

    @Test
    func lightAppearanceGraphicsColorsMeetNonTextContrast() throws {
        try assertContrast(of: Self.graphicsTokens.map { ($0.name, $0.color) }, style: .light, atLeast: 3.0)
    }

    @Test
    func darkAppearanceGraphicsColorsMeetNonTextContrast() throws {
        var graphics = Self.graphicsTokens.map { ($0.name, $0.color) }
        // In dark mode these accents carry data-bearing marks too and
        // pass 3:1 on the dark card.
        graphics.append(("ready", VitalPalette.ready))
        graphics.append(("sleepRem", VitalPalette.sleepRem))
        graphics.append(("stress", VitalPalette.stress))
        graphics.append(("battery", VitalPalette.battery))
        graphics.append(("stressBand2", VitalPalette.stressBand2))
        graphics.append(("stressBand3", VitalPalette.stressBand3))
        try assertContrast(of: graphics, style: .dark, atLeast: 3.0)
    }

    // MARK: User-fixed sub-threshold accents (regression lock)

    @Test
    func lightAppearanceSubThresholdAccentsStayAtMeasuredRatios() throws {
        for (name, color, measured) in Self.lockedLightAccents {
            let ratio = try #require(contrast(color, style: .light, against: VitalPalette.card))
            #expect(
                ratio >= measured - 0.02,
                "\(name) light contrast \(ratio) dropped below the measured \(measured)"
            )
        }
    }

    @Test
    func darkAppearanceSubThresholdAccentsStayAtMeasuredRatios() throws {
        for (name, color, measured) in Self.lockedDarkAccents {
            let ratio = try #require(contrast(color, style: .dark, against: VitalPalette.card))
            #expect(
                ratio >= measured - 0.02,
                "\(name) dark contrast \(ratio) dropped below the measured \(measured)"
            )
        }
    }

    // MARK: Page background: mesh-over-porcelain worst case

    @Test
    func lightAppearanceInkMeetsSmallTextContrastOnWorstCaseMeshPage() throws {
        try assertInkContrastOnWorstCaseMesh(style: .light)
    }

    @Test
    func darkAppearanceInkMeetsSmallTextContrastOnWorstCaseMeshPage() throws {
        try assertInkContrastOnWorstCaseMesh(style: .dark)
    }

    /// `ink` and `ink2` must stay >= 4.5:1 against every mesh accent of
    /// every screen area composited at the mesh's applied intensity over
    /// `porcelain` — the worst case the layer can produce behind
    /// page-level text.
    private func assertInkContrastOnWorstCaseMesh(style: UIUserInterfaceStyle) throws {
        let scheme = style == .dark ? ColorScheme.dark : .light
        let intensity = VitalMeshGradient.intensity(for: .dashboard, scheme: scheme)
        for area in VitalMeshArea.allCases {
            for accent in VitalMeshGradient.accentTokens(for: area) {
                let background = try #require(compositedBackgroundColor(accent, opacity: intensity, style: style))
                let backgroundLuminance = try #require(
                    luminance(red: background.red, green: background.green, blue: background.blue)
                )
                let ink = try #require(contrast(VitalPalette.ink, style: style, againstLuminance: backgroundLuminance))
                #expect(ink >= 4.5, "ink on \(area) wash: \(ink)")
                let ink2 = try #require(contrast(
                    VitalPalette.ink2,
                    style: style,
                    againstLuminance: backgroundLuminance
                ))
                #expect(ink2 >= 4.5, "ink2 on \(area) wash: \(ink2)")
            }
        }
    }

    // MARK: Helpers

    /// Asserts every named color reaches `threshold` against `card` in
    /// the given appearance.
    private func assertContrast(
        of tokens: [(String, Color)],
        style: UIUserInterfaceStyle,
        atLeast threshold: Double
    ) throws {
        for (name, color) in tokens {
            let ratio = try #require(contrast(color, style: style, against: VitalPalette.card))
            #expect(
                ratio >= threshold,
                "\(name) \(style == .dark ? "dark" : "light") contrast \(ratio) < \(threshold)"
            )
        }
    }

    /// The sRGB components of a palette accent composited at `opacity`
    /// over `porcelain` in gamma space, as the render composites it.
    private func compositedBackgroundColor(
        _ accent: Color,
        opacity: Double,
        style: UIUserInterfaceStyle
    ) -> (red: Double, green: Double, blue: Double)? {
        guard
            let accentRGBA = rgba(accent, style: style),
            let base = rgba(VitalPalette.porcelain, style: style) else
        {
            return nil
        }
        return (
            accentRGBA.red * opacity + base.red * (1 - opacity),
            accentRGBA.green * opacity + base.green * (1 - opacity),
            accentRGBA.blue * opacity + base.blue * (1 - opacity)
        )
    }

    /// WCAG 2.x contrast of a palette color against a resolved background.
    private func contrast(
        _ color: Color,
        style: UIUserInterfaceStyle,
        against background: Color
    ) -> Double? {
        guard let backgroundLuminance = luminance(background, style: style) else { return nil }
        return contrast(color, style: style, againstLuminance: backgroundLuminance)
    }

    /// WCAG 2.x contrast of a palette color against a background
    /// luminance.
    private func contrast(
        _ color: Color,
        style: UIUserInterfaceStyle,
        againstLuminance background: Double
    ) -> Double? {
        guard let value = luminance(color, style: style) else { return nil }
        let (high, low) = value > background ? (value, background) : (background, value)
        return (high + 0.05) / (low + 0.05)
    }

    /// WCAG 2.x relative luminance of a palette color resolved for an
    /// appearance.
    private func luminance(_ color: Color, style: UIUserInterfaceStyle) -> Double? {
        guard let components = rgba(color, style: style) else { return nil }
        return luminance(red: components.red, green: components.green, blue: components.blue)
    }

    /// WCAG 2.x relative luminance of sRGB components.
    private func luminance(red: Double, green: Double, blue: Double) -> Double {
        0.2126 * linearize(red) + 0.7152 * linearize(green) + 0.0722 * linearize(blue)
    }

    /// Resolves a palette color for an appearance to its sRGB components.
    private func rgba(_ color: Color, style: UIUserInterfaceStyle) -> (red: Double, green: Double, blue: Double)? {
        let uiColor = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return nil }
        return (Double(red), Double(green), Double(blue))
    }

    /// Linearizes one sRGB channel per the WCAG 2.x definition.
    private func linearize(_ channel: Double) -> Double {
        channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }
}
