import SwiftUI
import UIKit

/// Clinical instrument palette for the Field Instrument redesign (Phase 0).
///
/// Every token is a SwiftUI `Color` backed by explicit light/dark values,
/// so appearance switching is automatic. The hex values are locked by the
/// WCAG contrast audit in `FieldPaletteContrastTests`, measured against the
/// `surface` color of the same appearance:
/// - base colors carry large text (>= 3:1) and graphics (>= 3:1)
/// - `*Text` variants and the label colors carry small text (>= 4.5:1)
public enum FieldPalette {
    /// App background surface: #F5F5F7 light / #1C1C1E dark.
    public static let surface = dynamic(light: rgb(0xF5F5F7), dark: rgb(0x1C1C1E))

    /// Garmin brand blue for graphics and large text: #007CC3 light (4.1:1) /
    /// #0A84FF dark (4.7:1). Small text must use `garminBlueText`.
    public static let garminBlue = dynamic(light: rgb(0x007CC3), dark: rgb(0x0A84FF))

    /// Text-safe Garmin blue for small text: #00699E light (5.5:1) /
    /// #0A84FF dark (4.7:1).
    public static let garminBlueText = dynamic(light: rgb(0x00699E), dark: rgb(0x0A84FF))

    /// Heart Rate and negative status: #D32F2F light (4.6:1) / #FF453A dark
    /// (5.0:1). Text-safe in both appearances.
    public static let red = dynamic(light: rgb(0xD32F2F), dark: rgb(0xFF453A))

    /// Activity accent for graphics and large text: #E8542F light (3.4:1) /
    /// #FF9F0A dark (8.3:1). Small text must use `orangeText`.
    public static let orange = dynamic(light: rgb(0xE8542F), dark: rgb(0xFF9F0A))

    /// Text-safe orange for small text: #C2410C light (4.8:1) / #FF9F0A dark
    /// (8.3:1).
    public static let orangeText = dynamic(light: rgb(0xC2410C), dark: rgb(0xFF9F0A))

    /// Positive status (HRV, Body Battery): #1E7B34 light (4.9:1) / #30D158
    /// dark (8.4:1). Text-safe in both appearances.
    public static let green = dynamic(light: rgb(0x1E7B34), dark: rgb(0x30D158))

    /// Sleep accent: #5856D6 light (5.2:1) / #BF5AF2 dark (4.8:1).
    /// Text-safe in both appearances.
    public static let indigo = dynamic(light: rgb(0x5856D6), dark: rgb(0xBF5AF2))

    /// Caution status, replacing the retired muted gold: #A34A08 light (5.5:1)
    /// / #FFD60A dark (12.1:1). Text-safe in both appearances.
    public static let amber = dynamic(light: rgb(0xA34A08), dark: rgb(0xFFD60A))

    /// Optional HRV differentiation: #0E7490 light (4.9:1) / #64D2FF dark
    /// (9.9:1). Text-safe in both appearances.
    public static let teal = dynamic(light: rgb(0x0E7490), dark: rgb(0x64D2FF))

    /// Primary text: #1C1C1E light / #FFFFFF dark.
    public static let labelPrimary = dynamic(light: rgb(0x1C1C1E), dark: rgb(0xFFFFFF))

    /// Secondary text: #6E6E73 light (4.7:1) / #98989D dark (5.9:1).
    public static let labelSecondary = dynamic(light: rgb(0x6E6E73), dark: rgb(0x98989D))

    /// Builds an opaque SwiftUI color from a 0xRRGGBB value.
    private static func rgb(_ hex: Int) -> Color {
        Color(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    /// Builds a dynamic SwiftUI color resolving to `dark` in dark appearance
    /// and `light` otherwise, via a dynamic UIColor wrapper.
    private static func dynamic(light: Color, dark: Color) -> Color {
        let lightUI = UIColor(light)
        let darkUI = UIColor(dark)
        return Color(uiColor: UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? darkUI : lightUI
        })
    }
}
