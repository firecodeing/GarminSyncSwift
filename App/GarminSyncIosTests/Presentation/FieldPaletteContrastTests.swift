import SwiftUI
import Testing
import UIKit
@testable import GarminSyncIos

/// WCAG 2.x contrast audit locking the Field Instrument palette values.
///
/// Text-safe tokens (including `labelPrimary` and `labelSecondary`) must
/// reach 4.5:1 against the `surface` color of the same appearance; base-only
/// tokens (`garminBlue`, `orange`) must reach 3:1 for large text and
/// graphics. Changing a hex in `FieldPalette` without re-measuring fails
/// these tests.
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

    /// WCAG 2.x relative luminance of a palette color resolved for an appearance.
    private func luminance(_ color: Color, style: UIUserInterfaceStyle) -> Double? {
        let uiColor = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return nil }
        return 0.2126 * linearize(Double(red)) + 0.7152 * linearize(Double(green)) + 0.0722 * linearize(Double(blue))
    }

    /// WCAG 2.x contrast ratio between a palette color and a surface luminance.
    private func contrast(_ color: Color, style: UIUserInterfaceStyle, against surface: Double) -> Double? {
        guard let value = luminance(color, style: style) else { return nil }
        let (high, low) = value > surface ? (value, surface) : (surface, value)
        return (high + 0.05) / (low + 0.05)
    }

    /// Linearizes one sRGB channel per the WCAG 2.x definition.
    private func linearize(_ channel: Double) -> Double {
        channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }
}
