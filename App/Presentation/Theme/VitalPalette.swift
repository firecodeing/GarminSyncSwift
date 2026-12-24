import SwiftUI
import UIKit

/// Vital design-system palette, from the approved mockup
/// (`design/health-app-redesign.html`) with the user's Q11/Q12/Q9
/// refinements: neutral grey dark bases (no ink-green tint), a bright
/// teal readiness accent (no purple anywhere), a deeper green-teal HRV
/// accent kept distinct from readiness, and four stress band tokens.
/// Every token is a SwiftUI `Color` backed by explicit light/dark
/// values, so appearance switching is automatic.
///
/// Token roles, locked by the WCAG audit in `VitalPaletteContrastTests`:
/// - `ink`/`ink2` and the `*Text` variants carry small text (>= 4.5:1
///   against `card` of the same appearance);
/// - the accents that draw data-bearing marks as the sole visual carrier
///   reach >= 3:1 against `card` in both appearances;
/// - the remaining light-mode accents are mockup- or user-fixed values
///   measured below 3:1 (`ready`, `stress`, `battery`, `sleepRem`,
///   `sleepLight`, `awake`, and the vivid-yellow `stressBand3`, whose
///   band-3 bars carry a 1 pt `ink3` mitigation stroke per the
///   user-mandated exception); their exact ratios are regression-locked
///   by the audit so no hex changes without re-measuring.
public enum VitalPalette {
    // MARK: Bases

    /// Page background: #EDF1F0 light / #141414 dark (Q11 neutral grey).
    public static let porcelain = dynamic(light: rgb(0xEDF1F0), dark: rgb(0x141414))

    /// Card surface: #FFFFFF light / #1E1E1E dark. Opaque, so text inside
    /// cards never sits on the mesh gradient layer.
    public static let card = dynamic(light: rgb(0xFFFFFF), dark: rgb(0x1E1E1E))

    /// Quiet fill for chips and bar tracks: #F4F8F6 light / #282828 dark.
    public static let tint = dynamic(light: rgb(0xF4F8F6), dark: rgb(0x282828))

    /// Hairline borders and dividers: #DFE6E4 light / #2E2E2E dark.
    public static let hairline = dynamic(light: rgb(0xDFE6E4), dark: rgb(0x2E2E2E))

    // MARK: Ink

    /// Primary text: #0D1816 light / #F2F2F2 dark.
    public static let ink = dynamic(light: rgb(0x0D1816), dark: rgb(0xF2F2F2))

    /// Secondary text (takeaways, labels): #4B5B58 light / #A3A3A3 dark.
    public static let ink2 = dynamic(light: rgb(0x4B5B58), dark: rgb(0xA3A3A3))

    /// Tertiary text (units, captions): #84928F light / #707070 dark.
    public static let ink3 = dynamic(light: rgb(0x84928F), dark: rgb(0x707070))

    // MARK: Metric accents (graphics + large text)

    /// Heart rate accent: #E0473B light / #F0615A dark (4.09:1 light,
    /// 5.21:1 dark vs card). Small text must use `heartText`.
    public static let heart = dynamic(light: rgb(0xE0473B), dark: rgb(0xF0615A))

    /// Deep sleep stage: #3D50C8 light / #5A6BE0 dark (6.60:1 light,
    /// 3.66:1 dark vs card).
    public static let sleepDeep = dynamic(light: rgb(0x3D50C8), dark: rgb(0x5A6BE0))

    /// REM sleep stage: #8B93F0 light / #9AA1F5 dark (2.79:1 light, 6.98:1
    /// dark vs card — a categorical stage fill; identity is redundantly
    /// labeled by distribution rows and VoiceOver summaries).
    public static let sleepRem = dynamic(light: rgb(0x8B93F0), dark: rgb(0x9AA1F5))

    /// Light sleep stage: #C6CDF7 light / #4A5470 dark (1.56:1 light,
    /// 2.22:1 dark vs card — categorical stage fill, see `sleepRem`).
    public static let sleepLight = dynamic(light: rgb(0xC6CDF7), dark: rgb(0x4A5470))

    /// Awake stage: #9AA5A2 light / #5C5C5C dark (2.54:1 light, 2.49:1
    /// dark vs card — categorical stage fill, see `sleepRem`).
    public static let awake = dynamic(light: rgb(0x9AA5A2), dark: rgb(0x5C5C5C))

    /// Stress accent (pills, badges, non-bar uses): #E8862E light /
    /// #F09A4E dark (2.66:1 light, 7.49:1 dark vs card; the light value
    /// is a mockup-fixed stroke color whose series is always summarized
    /// by stat rows and VoiceOver). Small text must use `stressText`.
    public static let stress = dynamic(light: rgb(0xE8862E), dark: rgb(0xF09A4E))

    /// Body Battery accent: #C99A1F light / #DDB13E dark (2.58:1 light,
    /// 8.28:1 dark vs card; see `stress`). Small text must use
    /// `batteryText`.
    public static let battery = dynamic(light: rgb(0xC99A1F), dark: rgb(0xDDB13E))

    /// Energy / activity accent: #12A87A light / #2FBF92 dark (3.04:1
    /// light, 7.14:1 dark vs card). Small text must use `energyText`.
    public static let energy = dynamic(light: rgb(0x12A87A), dark: rgb(0x2FBF92))

    /// HRV accent, deep green-teal (Q12, distinct from readiness):
    /// #157F72 light / #2AAFA2 dark (4.87:1 light, 6.15:1 dark vs
    /// card). Small text must use `hrvText`.
    public static let hrv = dynamic(light: rgb(0x157F72), dark: rgb(0x2AAFA2))

    /// Readiness accent, bright teal (Q12 — the main accent, no purple
    /// anywhere): #0BA8A0 light / #1FD6CB dark (2.95:1 light — a
    /// user-fixed value regression-locked below the 3:1 graphics bar,
    /// its small text uses `readyText` — / 9.16:1 dark vs card). Used
    /// for the gauge arc, band word, info badges, tab active tint, and
    /// navigation accents.
    public static let ready = dynamic(light: rgb(0x0BA8A0), dark: rgb(0x1FD6CB))

    /// Positive status: #12A87A light / #2FBF92 dark (3.04:1 light,
    /// 7.14:1 dark vs card). Small text must use `energyText` (same hue
    /// family).
    public static let good = dynamic(light: rgb(0x12A87A), dark: rgb(0x2FBF92))

    // MARK: Stress band tokens (Q9, refined twice)
    // Four distinct band colors for the stress bar chart, one per
    // stress band, edges per `StressCategoryMapper` (0-25 / 26-50 /
    // 51-75 / 76-100). The only colors a stress bar may take.

    /// Stress band 1 (0-25, rest): bright blue #2F7BFF light (3.89:1 vs
    /// card) / #7FA5FF dark (6.93:1).
    public static let stressBand1 = dynamic(light: rgb(0x2F7BFF), dark: rgb(0x7FA5FF))

    /// Stress band 2 (26-50, low): green #19B24C light (2.79:1 vs card —
    /// a user-fixed value, regression-locked) / #3ED17B dark (8.42:1).
    public static let stressBand2 = dynamic(light: rgb(0x19B24C), dark: rgb(0x3ED17B))

    /// Stress band 3 (51-75, medium): vivid yellow #FFD60A light /
    /// #FFE14D dark — the user-mandated exception (vivid yellow cannot
    /// reach 3:1 on the light card, 1.41:1), mitigated by a 1 pt `ink3`
    /// hairline stroke around band-3 bars; 12.80:1 dark vs card.
    public static let stressBand3 = dynamic(light: rgb(0xFFD60A), dark: rgb(0xFFE14D))

    /// Stress band 4 (76-100, high stress): red #FF3B30 light (3.55:1
    /// vs card) / #FF6259 dark (5.67:1).
    public static let stressBand4 = dynamic(light: rgb(0xFF3B30), dark: rgb(0xFF6259))

    // MARK: Small-text-safe variants
    // Dark values equal the accent's dark value (already >= 4.5:1 on the
    // dark card); light values are darkened mockup/user hues measured to
    // pass 4.5:1 on the light card. Locked by
    // `VitalPaletteContrastTests`.

    /// Heart rate small text: #B0231B light (6.77:1) / #F0615A dark (5.21:1).
    public static let heartText = dynamic(light: rgb(0xB0231B), dark: rgb(0xF0615A))

    /// Stress small text: #A8590F light (5.12:1) / #F09A4E dark (7.49:1).
    public static let stressText = dynamic(light: rgb(0xA8590F), dark: rgb(0xF09A4E))

    /// Body Battery small text: #806414 light (5.60:1) / #DDB13E dark
    /// (8.28:1).
    public static let batteryText = dynamic(light: rgb(0x806414), dark: rgb(0xDDB13E))

    /// Energy / activity small text: #0C7A5C light (5.31:1) / #2FBF92
    /// dark (7.14:1). Also the text-safe variant of `good` (same hue
    /// family).
    public static let energyText = dynamic(light: rgb(0x0C7A5C), dark: rgb(0x2FBF92))

    /// HRV small text: #0E6257 light (7.23:1) / #2AAFA2 dark (6.15:1).
    public static let hrvText = dynamic(light: rgb(0x0E6257), dark: rgb(0x2AAFA2))

    /// Readiness small text: #00776F light (5.43:1) / #1FD6CB dark
    /// (9.16:1).
    public static let readyText = dynamic(light: rgb(0x00776F), dark: rgb(0x1FD6CB))

    /// REM-indigo small text: #5A63C4 light (5.23:1) / #9AA1F5 dark
    /// (6.98:1). The text-safe variant of the sleep metric's indigo
    /// family.
    public static let sleepRemText = dynamic(light: rgb(0x5A63C4), dark: rgb(0x9AA1F5))

    /// Stress band 1 small text / low-intensity blend anchor:
    /// #1B5FD6 light (5.75:1) / #7FA5FF dark (6.93:1).
    public static let stressBand1Text = dynamic(light: rgb(0x1B5FD6), dark: rgb(0x7FA5FF))

    /// Stress band 2 small text / blend anchor: #0E7A33 light (5.45:1) /
    /// #3ED17B dark (8.42:1).
    public static let stressBand2Text = dynamic(light: rgb(0x0E7A33), dark: rgb(0x3ED17B))

    /// Stress band 3 small text / blend anchor: #8A7000 light (4.77:1) /
    /// #FFE14D dark (12.80:1).
    public static let stressBand3Text = dynamic(light: rgb(0x8A7000), dark: rgb(0xFFE14D))

    /// Stress band 4 small text / blend anchor: #C71F14 light (5.78:1) /
    /// #FF6259 dark (5.67:1).
    public static let stressBand4Text = dynamic(light: rgb(0xC71F14), dark: rgb(0xFF6259))

    // MARK: Helpers

    /// Builds an opaque SwiftUI color from a 0xRRGGBB value.
    private static func rgb(_ hex: Int) -> Color {
        Color(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    /// Builds a dynamic SwiftUI color resolving to `dark` in dark
    /// appearance and `light` otherwise, via a dynamic UIColor wrapper.
    private static func dynamic(light: Color, dark: Color) -> Color {
        let lightUI = UIColor(light)
        let darkUI = UIColor(dark)
        return Color(uiColor: UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? darkUI : lightUI
        })
    }
}
