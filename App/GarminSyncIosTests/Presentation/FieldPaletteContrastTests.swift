import SwiftUI
import Testing
import UIKit
@testable import GarminSyncIos

/// WCAG 2.x contrast audit locking the Field Instrument palette values.
///
/// Text-safe tokens (including `labelPrimary` and `labelSecondary`) must
/// reach 4.5:1 against the `surface` color of the same appearance; base-only
/// tokens (`garminBlue`, `orange`) must reach 3:1 for large text and
/// graphics. The status pill label (`labelPrimary`) must reach 4.5:1 against
/// the composited pill background — the tint at the pill's background
/// opacity over the `surface`. Changing a hex in `FieldPalette` without
/// re-measuring fails these tests.
struct FieldPaletteContrastTests {
    @Test
    func lightAppearanceTextSafeColorsMeetSmallTextContrast() throws {
        let surface = try #require(luminance(FieldPalette.surface, style: .light))
        let garminBlueText = try #require(contrast(FieldPalette.garminBlueText, style: .light, against: surface))
        #expect(garminBlueText >= 4.5)
        let red = try #require(contrast(FieldPalette.red, style: .light, against: surface))
        #expect(red >= 4.5)
        let orangeText = try #require(contrast(FieldPalette.orangeText, style: .light, against: surface))
        #expect(orangeText >= 4.5)
        let green = try #require(contrast(FieldPalette.green, style: .light, against: surface))
        #expect(green >= 4.5)
        let indigo = try #require(contrast(FieldPalette.indigo, style: .light, against: surface))
        #expect(indigo >= 4.5)
        let amber = try #require(contrast(FieldPalette.amber, style: .light, against: surface))
        #expect(amber >= 4.5)
        let teal = try #require(contrast(FieldPalette.teal, style: .light, against: surface))
        #expect(teal >= 4.5)
        let labelPrimary = try #require(contrast(FieldPalette.labelPrimary, style: .light, against: surface))
        #expect(labelPrimary >= 4.5)
        let labelSecondary = try #require(contrast(FieldPalette.labelSecondary, style: .light, against: surface))
        #expect(labelSecondary >= 4.5)
    }

    @Test
    func darkAppearanceTextSafeColorsMeetSmallTextContrast() throws {
        let surface = try #require(luminance(FieldPalette.surface, style: .dark))
        let garminBlueText = try #require(contrast(FieldPalette.garminBlueText, style: .dark, against: surface))
        #expect(garminBlueText >= 4.5)
        let red = try #require(contrast(FieldPalette.red, style: .dark, against: surface))
        #expect(red >= 4.5)
        let orangeText = try #require(contrast(FieldPalette.orangeText, style: .dark, against: surface))
        #expect(orangeText >= 4.5)
        let green = try #require(contrast(FieldPalette.green, style: .dark, against: surface))
        #expect(green >= 4.5)
        let indigo = try #require(contrast(FieldPalette.indigo, style: .dark, against: surface))
        #expect(indigo >= 4.5)
        let amber = try #require(contrast(FieldPalette.amber, style: .dark, against: surface))
        #expect(amber >= 4.5)
        let teal = try #require(contrast(FieldPalette.teal, style: .dark, against: surface))
        #expect(teal >= 4.5)
        let labelPrimary = try #require(contrast(FieldPalette.labelPrimary, style: .dark, against: surface))
        #expect(labelPrimary >= 4.5)
        let labelSecondary = try #require(contrast(FieldPalette.labelSecondary, style: .dark, against: surface))
        #expect(labelSecondary >= 4.5)
    }

    @Test
    func lightAppearanceBaseColorsMeetLargeTextContrast() throws {
        let surface = try #require(luminance(FieldPalette.surface, style: .light))
        let garminBlue = try #require(contrast(FieldPalette.garminBlue, style: .light, against: surface))
        #expect(garminBlue >= 3.0)
        let orange = try #require(contrast(FieldPalette.orange, style: .light, against: surface))
        #expect(orange >= 3.0)
    }

    @Test
    func darkAppearanceBaseColorsMeetLargeTextContrast() throws {
        let surface = try #require(luminance(FieldPalette.surface, style: .dark))
        let garminBlue = try #require(contrast(FieldPalette.garminBlue, style: .dark, against: surface))
        #expect(garminBlue >= 3.0)
        let orange = try #require(contrast(FieldPalette.orange, style: .dark, against: surface))
        #expect(orange >= 3.0)
    }

    @Test
    func lightAppearancePillLabelMeetsSmallTextContrast() throws {
        for tint in StatusPill.Tint.allCases {
            let ratio = try #require(pillLabelContrast(tint, style: .light))
            #expect(ratio >= 4.5)
        }
    }

    @Test
    func darkAppearancePillLabelMeetsSmallTextContrast() throws {
        for tint in StatusPill.Tint.allCases {
            let ratio = try #require(pillLabelContrast(tint, style: .dark))
            #expect(ratio >= 4.5)
        }
    }

    /// WCAG 2.x contrast of the pill label (`FieldPalette.labelPrimary`)
    /// against the composited pill background: the tint at the pill's
    /// background opacity over the appearance `surface`.
    private func pillLabelContrast(_ tint: StatusPill.Tint, style: UIUserInterfaceStyle) -> Double? {
        let opacity = StatusPill.backgroundOpacity(isDark: style == .dark)
        guard
            let tintColor = rgba(tint.background, style: style),
            let surface = rgba(FieldPalette.surface, style: style),
            let label = rgba(FieldPalette.labelPrimary, style: style) else { return nil }
        let background = (
            red: tintColor.red * opacity + surface.red * (1 - opacity),
            green: tintColor.green * opacity + surface.green * (1 - opacity),
            blue: tintColor.blue * opacity + surface.blue * (1 - opacity)
        )
        return contrast(
            luminance(red: label.red, green: label.green, blue: label.blue),
            luminance(red: background.red, green: background.green, blue: background.blue)
        )
    }

    /// WCAG 2.x relative luminance of a palette color resolved for an appearance.
    private func luminance(_ color: Color, style: UIUserInterfaceStyle) -> Double? {
        guard let components = rgba(color, style: style) else { return nil }
        return luminance(red: components.red, green: components.green, blue: components.blue)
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

    /// WCAG 2.x relative luminance of sRGB components.
    private func luminance(red: Double, green: Double, blue: Double) -> Double {
        0.2126 * linearize(red) + 0.7152 * linearize(green) + 0.0722 * linearize(blue)
    }

    /// WCAG 2.x contrast ratio between a palette color and a surface luminance.
    private func contrast(_ color: Color, style: UIUserInterfaceStyle, against surface: Double) -> Double? {
        guard let value = luminance(color, style: style) else { return nil }
        return contrast(value, surface)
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
