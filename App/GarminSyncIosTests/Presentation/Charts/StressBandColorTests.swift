import SwiftUI
import Testing
import UIKit
@testable import Domain
@testable import Presentation

/// Locks the stress band mapping (AC-T5, Q9, AC-P14): boundary values map
/// to the correct band token per the `StressCategoryMapper` ranges, the
/// four band colors are pairwise distinct, within-band intensity is
/// monotonic, the within-band blend follows the HTML `#mini-stress`
/// grammar — the band color blended toward the `card` surface as the low
/// anchor (kept at the HTML 45% wherever it holds the graphics floor,
/// the card fraction reduced only as far as needed otherwise, deepened
/// toward the band's small-text token where the band token itself is
/// user-fixed below the floor) rising monotonically to the full band
/// color at the band top — bands 1, 2 and 4 keep the >= 3:1 graphics
/// contrast on `card` in both appearances, band-3 bars render with their
/// 1 pt `ink3` mitigation stroke (the user-mandated vivid-yellow
/// exception), and out-of-range values clamp.
struct StressBandColorTests {
    // MARK: Band boundaries

    @Test
    func boundaryValuesMapToTheCorrectBand() {
        let expectations: [(value: Int, band: StressBandColor.Band)] = [
            (0, .one),
            (25, .one),
            (26, .two),
            (50, .two),
            (51, .three),
            (75, .three),
            (76, .four),
            (100, .four),
        ]
        for (value, band) in expectations {
            #expect(
                StressBandColor.Band.containing(value) == band,
                "\(value) maps to the wrong band"
            )
        }
    }

    @Test
    func bandEdgesMatchStressCategoryMapperRanges() {
        // The mapper's ranges: Rest 0-25, Low 26-50, Medium 51-75,
        // High 76-100 — the bar color must agree with every label.
        #expect(StressCategoryMapper.label(for: 25) == String(localized: "rest"))
        #expect(StressBandColor.Band.containing(25) == .one)
        #expect(StressCategoryMapper.label(for: 26) == String(localized: "low"))
        #expect(StressBandColor.Band.containing(26) == .two)
        #expect(StressCategoryMapper.label(for: 51) == String(localized: "medium"))
        #expect(StressBandColor.Band.containing(51) == .three)
        #expect(StressCategoryMapper.label(for: 76) == String(localized: "high"))
        #expect(StressBandColor.Band.containing(76) == .four)
    }

    @Test
    func outOfRangeValuesClampToTheNearestBand() {
        #expect(StressBandColor.Band.containing(-10) == .one)
        #expect(StressBandColor.Band.containing(150) == .four)
        #expect(StressBandColor.intensity(for: -10) == 0.55)
        #expect(StressBandColor.intensity(for: 150) == 1.0)
    }

    // MARK: Distinct band colors

    @Test
    func bandColorsArePairwiseDistinctInBothAppearances() throws {
        let bands: [StressBandColor.Band] = [.one, .two, .three, .four]
        for style in [UIUserInterfaceStyle.light, .dark] {
            var resolved: [(red: Double, green: Double, blue: Double)] = []
            for band in bands {
                resolved.append(try #require(rgba(band.color, style: style)))
            }
            for i in 0..<resolved.count {
                for j in (i + 1)..<resolved.count {
                    #expect(
                        resolved[i] != resolved[j],
                        "bands \(i + 1) and \(j + 1) share a color"
                    )
                }
            }
        }
    }

    // MARK: Within-band intensity

    @Test
    func intensityIsMonotonicWithinABand() {
        for band in [StressBandColor.Band.one, .two, .three, .four] {
            var previous: Double?
            for value in band.lowerBound...band.upperBound {
                let intensity = StressBandColor.intensity(for: value)
                #expect(intensity >= 0.55)
                #expect(intensity <= 1.0)
                if let previous {
                    #expect(intensity >= previous, "value \(value) is less intense than its predecessor")
                }
                previous = intensity
            }
        }
    }

    @Test
    func intensityFormulaMatchesTheSpec() {
        // intensity = 0.55 + 0.45 x (value - bandLower) / bandUpper - bandLower.
        #expect(abs(StressBandColor.intensity(for: 0) - 0.55) < 0.0001)
        #expect(abs(StressBandColor.intensity(for: 13) - 0.55 - 0.45 * 13.0 / 25.0) < 0.0001)
        #expect(abs(StressBandColor.intensity(for: 50) - 1.0) < 0.0001)
        #expect(abs(StressBandColor.intensity(for: 100) - 1.0) < 0.0001)
    }

    // MARK: Contrast floor

    // MARK: Within-band blend toward the card

    @Test
    func paleAnchorsStayTokenDerivedAndHoldTheFloor() throws {
        // The pale-anchor derivation (the readiness-banner precedent):
        // band 3 keeps the HTML 45% card pale behind its mitigation
        // stroke in both appearances, and every floor band keeps the
        // HTML pale wherever it already holds the graphics floor (all
        // bands in dark mode); in light mode bands 1 and 4 reduce the
        // card fraction only as far as needed, and band 2 — whose full
        // token is user-fixed below the floor — deepens toward its
        // small-text token. Every anchor stays a blend of palette
        // tokens, never another color.
        for style in [UIUserInterfaceStyle.light, .dark] {
            for band in [StressBandColor.Band.one, .two, .three, .four] {
                let pale = try #require(rgba(StressBandColor.paleColor(for: band), style: style))
                let bandRGB = try #require(rgba(band.color, style: style))
                let cardRGB = try #require(rgba(VitalPalette.card, style: style))

                if band == .three || style == .dark {
                    // The HTML pale holds the graphics floor here (band
                    // 3 is exempt), so the anchor is the untouched 45%
                    // card blend — never reduced more than needed.
                    assertMix(pale, from: bandRGB, to: cardRGB, fraction: 0.45)
                } else if band == .two {
                    // The band-2 token itself is below the floor in
                    // light mode: the anchor deepens toward the band's
                    // small-text token.
                    let textRGB = try #require(rgba(VitalPalette.stressBand2Text, style: style))
                    let fraction = try #require(
                        blendFraction(of: pale, from: bandRGB, to: textRGB)
                    )
                    #expect(
                        fraction > 0 && fraction <= 1,
                        "band 2 light anchor is not a blend toward its small-text token"
                    )
                } else {
                    // Bands 1 and 4 keep the card direction with the
                    // fraction reduced below the HTML pale — the 45%
                    // blend drops their light-mode bottoms below the
                    // floor.
                    let fraction = try #require(
                        blendFraction(of: pale, from: bandRGB, to: cardRGB)
                    )
                    #expect(
                        fraction > 0 && fraction < 0.45,
                        "band \(band) light anchor is not a reduced card blend"
                    )
                }

                // The within-band grammar: the band-bottom bar blends
                // the anchor toward the band color by the within-band
                // intensity, and the band-top bar is the full band
                // token.
                let bottom = try #require(
                    rgba(StressBandColor.color(for: band.lowerBound), style: style)
                )
                assertMix(
                    bottom,
                    from: pale,
                    to: bandRGB,
                    fraction: StressBandColor.intensity(for: band.lowerBound)
                )
                let top = try #require(
                    rgba(StressBandColor.color(for: band.upperBound), style: style)
                )
                assertMix(top, from: bandRGB, to: bandRGB, fraction: 1.0)
            }
        }
    }

    @Test
    func bandBottomBarsKeepTheGraphicsContrastFloor() throws {
        // AC-P14: the band-bottom bar — the weakest blend a floor band
        // renders — keeps at least 3:1 against the card in both
        // appearances. The HTML 45% card pale drops the light-mode
        // bottoms to ≈ 2.91 / 2.29 / 2.93, so the derivation reduces
        // the card fraction (bands 1 and 4) and deepens band 2 toward
        // its small-text token (its full token is user-fixed at
        // 2.79:1) — never below the floor.
        for style in [UIUserInterfaceStyle.light, .dark] {
            let cardLuminance = try #require(luminance(VitalPalette.card, style: style))
            for band in [StressBandColor.Band.one, .two, .four] {
                let bottom = StressBandColor.color(for: band.lowerBound)
                let colorLuminance = try #require(luminance(bottom, style: style))
                let ratio = contrast(colorLuminance, cardLuminance)
                #expect(
                    ratio >= StressBandColor.graphicsContrastFloor,
                    "band \(band) band-bottom contrast \(ratio) < 3.0 in \(style == .dark ? "dark" : "light")"
                )
            }
        }
    }

    @Test
    func fullIntensityBandColorsStayAtTheirMeasuredRatios() throws {
        // Bands 1 and 4 meet 3:1 at full intensity in both appearances.
        // The light-mode full-intensity band-2 green (#19B24C) is a
        // user-fixed Q9 value measured at 2.79:1 — below the 3:1
        // graphics bar by the same user-mandated rule as band 3; it is
        // regression-locked here so changing the hex without
        // re-measuring fails the suite.
        for style in [UIUserInterfaceStyle.light, .dark] {
            let cardLuminance = try #require(luminance(VitalPalette.card, style: style))
            for band in [StressBandColor.Band.one, .four] {
                let color = StressBandColor.color(for: band.upperBound)
                let colorLuminance = try #require(luminance(color, style: style))
                #expect(contrast(colorLuminance, cardLuminance) >= 3.0)
            }
            let bandTwo = StressBandColor.color(for: StressBandColor.Band.two.upperBound)
            let bandTwoLuminance = try #require(luminance(bandTwo, style: style))
            let ratio = contrast(bandTwoLuminance, cardLuminance)
            let floor = style == .dark ? 3.0 : 2.77
            #expect(ratio >= floor, "band 2 full-intensity contrast \(ratio) dropped below \(floor)")
        }
    }

    @Test
    func fullIntensityBandColorEqualsTheBandToken() throws {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let color = StressBandColor.color(for: 100)
            let resolved = try #require(rgba(color, style: style))
            let token = try #require(rgba(VitalPalette.stressBand4, style: style))
            #expect(abs(resolved.red - token.red) < 0.001)
            #expect(abs(resolved.green - token.green) < 0.001)
            #expect(abs(resolved.blue - token.blue) < 0.001)
        }
    }

    // MARK: Band-3 mitigation

    @Test
    func bandThreeBarsCarryTheMitigationStroke() {
        #expect(StressBandColor.needsMitigationStroke(for: 51))
        #expect(StressBandColor.needsMitigationStroke(for: 75))
        #expect(!StressBandColor.needsMitigationStroke(for: 50))
        #expect(!StressBandColor.needsMitigationStroke(for: 76))
        #expect(!StressBandColor.needsMitigationStroke(for: 10))
    }

    // MARK: Helpers

    /// Asserts `actual` is the component-wise mix of `from` and `to` at
    /// `fraction`.
    private func assertMix(
        _ actual: (red: Double, green: Double, blue: Double),
        from: (red: Double, green: Double, blue: Double),
        to: (red: Double, green: Double, blue: Double),
        fraction: Double
    ) {
        let expected = [
            from.red + (to.red - from.red) * fraction,
            from.green + (to.green - from.green) * fraction,
            from.blue + (to.blue - from.blue) * fraction,
        ]
        let actualRGB = [actual.red, actual.green, actual.blue]
        for index in 0..<3 {
            #expect(abs(actualRGB[index] - expected[index]) < 0.001)
        }
    }

    /// The blend fraction of `actual` on the line from `from` to `to`,
    /// or nil when the color is not collinear with the two targets
    /// (channels where the target equals the source are skipped).
    private func blendFraction(
        of actual: (red: Double, green: Double, blue: Double),
        from: (red: Double, green: Double, blue: Double),
        to: (red: Double, green: Double, blue: Double)
    ) -> Double? {
        let channels = [
            (actual.red, from.red, to.red),
            (actual.green, from.green, to.green),
            (actual.blue, from.blue, to.blue),
        ]
        var fractions: [Double] = []
        for (value, start, end) in channels {
            let delta = end - start
            if abs(delta) < 0.01 { continue }
            fractions.append((value - start) / delta)
        }
        guard let first = fractions.first else { return nil }
        for fraction in fractions {
            if abs(fraction - first) > 0.01 { return nil }
        }
        return first
    }

    /// Resolves a palette color for an appearance to its sRGB components;
    /// nil when the color fails to resolve.
    private func rgba(
        _ color: Color,
        style: UIUserInterfaceStyle
    ) -> (red: Double, green: Double, blue: Double)? {
        let uiColor = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
            return nil
        }
        return (Double(red), Double(green), Double(blue))
    }

    /// WCAG 2.x relative luminance of a resolved color; nil when the
    /// color fails to resolve.
    private func luminance(_ color: Color, style: UIUserInterfaceStyle) -> Double? {
        guard let components = rgba(color, style: style) else {
            return nil
        }
        return luminance(red: components.red, green: components.green, blue: components.blue)
    }

    /// WCAG 2.x relative luminance of sRGB components.
    private func luminance(red: Double, green: Double, blue: Double) -> Double {
        0.2126 * linearize(red) + 0.7152 * linearize(green) + 0.0722 * linearize(blue)
    }

    /// WCAG 2.x contrast ratio between two luminances.
    private func contrast(_ first: Double, _ second: Double) -> Double {
        let (high, low) = first > second ? (first, second) : (second, first)
        return (high + 0.05) / (low + 0.05)
    }

    /// Linearizes one sRGB channel per the WCAG 2.x definition.
    private func linearize(_ channel: Double) -> Double {
        channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }
}
