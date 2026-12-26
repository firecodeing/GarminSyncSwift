import SwiftUI
import Testing
import UIKit
@testable import Domain
@testable import Presentation

/// Locks the `VitalMeshGradient` atmospheric page layer (AC-T4): every
/// screen-area color set resolves distinct light and dark variants from
/// `VitalPalette` (via `UIColor` per `userInterfaceStyle`, never a
/// hardcoded hex), every accent opacity stays within the intensity cap
/// (<= 0.10 light / <= 0.14 dark), `ink` and `ink2` still reach 4.5:1
/// against the strongest composited gradient-over-`porcelain`
/// background in both appearances, and the layer exposes no
/// accessibility elements. The layer is static — no animation API is
/// involved, so reduced motion is vacuously satisfied.
@MainActor
struct VitalMeshGradientTests {
    /// One resolved color: sRGB components plus alpha.
    private typealias RGBA = (red: Double, green: Double, blue: Double, alpha: Double)

    // MARK: Light/dark variants

    @Test
    func everyAreaResolvesDistinctLightAndDarkColors() throws {
        for area in VitalMeshArea.allCases {
            let light = try #require(resolve(VitalMeshGradient.meshColors(for: area, scheme: .light), style: .light))
            let dark = try #require(resolve(VitalMeshGradient.meshColors(for: area, scheme: .dark), style: .dark))
            #expect(light.count == dark.count)
            let anyDiffers = zip(light, dark).contains { lightColor, darkColor in
                lightColor.red != darkColor.red
                    || lightColor.green != darkColor.green
                    || lightColor.blue != darkColor.blue
                    || lightColor.alpha != darkColor.alpha
            }
            #expect(anyDiffers, "\(area) resolves identical light and dark mesh sets")
        }
    }

    @Test
    func everyAreaColorComesFromTheVitalPalette() throws {
        let allowedTokens: [Color] = [
            VitalPalette.heart,
            VitalPalette.sleepDeep,
            VitalPalette.sleepRem,
            VitalPalette.stress,
            VitalPalette.battery,
            VitalPalette.energy,
            VitalPalette.hrv,
            VitalPalette.ready,
            VitalPalette.stressBand1,
            VitalPalette.stressBand4,
        ]
        for style in [UIUserInterfaceStyle.light, .dark] {
            let allowed = try #require(resolve(allowedTokens, style: style))
            for area in VitalMeshArea.allCases {
                let scheme = style == .dark ? ColorScheme.dark : .light
                let colors = try #require(resolve(
                    VitalMeshGradient.meshColors(for: area, scheme: scheme),
                    style: style
                ))
                for color in colors where color.alpha > 0 {
                    #expect(
                        allowed.contains {
                            abs($0.red - color.red) < 0.002
                                && abs($0.green - color.green) < 0.002
                                && abs($0.blue - color.blue) < 0.002
                        },
                        "\(area) carries a color outside the Vital palette in \(style == .dark ? "dark" : "light")"
                    )
                }
            }
        }
    }

    // MARK: Intensity cap

    @Test
    func everyAreaIntensityStaysWithinCap() {
        for area in VitalMeshArea.allCases {
            let light = VitalMeshGradient.intensity(for: area, scheme: .light)
            let dark = VitalMeshGradient.intensity(for: area, scheme: .dark)
            #expect(light <= VitalMeshGradient.lightIntensityCap)
            #expect(dark <= VitalMeshGradient.darkIntensityCap)
            #expect(light > 0)
            #expect(dark > 0)
        }
    }

    @Test
    func everyAreaCarriesThreeToFiveAccents() {
        for area in VitalMeshArea.allCases {
            let count = VitalMeshGradient.accentTokens(for: area).count
            #expect(count >= 3, "\(area) carries only \(count) accents")
            #expect(count <= 5, "\(area) carries \(count) accents")
        }
    }

    @Test
    func everyResolvedMeshColorAlphaStaysWithinCap() throws {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let scheme = style == .dark ? ColorScheme.dark : .light
            let cap = style == .dark
                ? VitalMeshGradient.darkIntensityCap
                : VitalMeshGradient.lightIntensityCap
            for area in VitalMeshArea.allCases {
                let colors = try #require(resolve(
                    VitalMeshGradient.meshColors(for: area, scheme: scheme),
                    style: style
                ))
                for color in colors {
                    #expect(
                        color.alpha <= cap + 0.005,
                        "\(area) resolves an over-cap alpha \(color.alpha)"
                    )
                }
            }
        }
    }

    // MARK: Contrast on the composited page

    @Test
    func inkKeepsSmallTextContrastOnStrongestCompositedBackground() throws {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let scheme = style == .dark ? ColorScheme.dark : .light
            for area in VitalMeshArea.allCases {
                let intensity = VitalMeshGradient.intensity(for: area, scheme: scheme)
                for accent in VitalMeshGradient.accentTokens(for: area) {
                    let background = try #require(composited(accent, opacity: intensity, style: style))
                    let backgroundLuminance = luminance(
                        red: background.red,
                        green: background.green,
                        blue: background.blue
                    )
                    let ink = try #require(contrast(VitalPalette.ink, style: style, against: backgroundLuminance))
                    #expect(ink >= 4.5, "\(area) ink contrast \(ink) on the composited wash")
                    let ink2 = try #require(contrast(VitalPalette.ink2, style: style, against: backgroundLuminance))
                    #expect(ink2 >= 4.5, "\(area) ink2 contrast \(ink2) on the composited wash")
                }
            }
        }
    }

    // MARK: Accessibility

    @Test
    func meshLayerExposesNoAccessibilityElements() {
        let host = UIHostingController(rootView: VitalMeshGradient(area: .dashboard))
        host.view.frame = CGRect(x: 0, y: 0, width: 200, height: 400)
        host.view.layoutIfNeeded()
        #expect((host.view.accessibilityElements ?? []).isEmpty)
        #expect(!host.view.isAccessibilityElement)
    }

    // MARK: Helpers

    /// Resolves colors via `UIColor` for an appearance to sRGB
    /// components and alpha; nil when a color fails to resolve.
    private func resolve(_ colors: [Color], style: UIUserInterfaceStyle) -> [RGBA]? {
        var resolved: [RGBA] = []
        for color in colors {
            let uiColor = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
            var red: CGFloat = 0
            var green: CGFloat = 0
            var blue: CGFloat = 0
            var alpha: CGFloat = 0
            guard uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
                return nil
            }
            resolved.append((Double(red), Double(green), Double(blue), Double(alpha)))
        }
        return resolved
    }

    /// The sRGB components of an accent composited at `opacity` over
    /// `porcelain` in gamma space, as the render composites it.
    private func composited(
        _ accent: Color,
        opacity: Double,
        style: UIUserInterfaceStyle
    ) -> RGBA? {
        guard
            let accentRGBA = resolve([accent], style: style)?.first,
            let base = resolve([VitalPalette.porcelain], style: style)?.first else
        {
            return nil
        }
        return (
            accentRGBA.red * opacity + base.red * (1 - opacity),
            accentRGBA.green * opacity + base.green * (1 - opacity),
            accentRGBA.blue * opacity + base.blue * (1 - opacity),
            1
        )
    }

    /// WCAG 2.x contrast of a palette color against a background
    /// luminance.
    private func contrast(
        _ color: Color,
        style: UIUserInterfaceStyle,
        against backgroundLuminance: Double
    ) -> Double? {
        guard let components = resolve([color], style: style)?.first else {
            return nil
        }
        let value = luminance(red: components.red, green: components.green, blue: components.blue)
        let (high, low) = value > backgroundLuminance ? (value, backgroundLuminance) : (backgroundLuminance, value)
        return (high + 0.05) / (low + 0.05)
    }

    /// WCAG 2.x relative luminance of sRGB components.
    private func luminance(red: Double, green: Double, blue: Double) -> Double {
        0.2126 * linearize(red) + 0.7152 * linearize(green) + 0.0722 * linearize(blue)
    }

    /// Linearizes one sRGB channel per the WCAG 2.x definition.
    private func linearize(_ channel: Double) -> Double {
        channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }
}
