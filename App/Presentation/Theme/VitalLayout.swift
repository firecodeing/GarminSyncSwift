import SwiftUI

/// Vital design-system layout metrics, from the approved mockup
/// (`design/health-app-redesign.html`).
public enum VitalLayout {
    /// Horizontal page inset.
    public static let screenInset: CGFloat = 20

    /// Page top inset (HTML `.appbody { padding: 10px 20px 24px }`).
    public static let screenInsetTop: CGFloat = 10

    /// Page bottom inset (HTML `.appbody { padding: 10px 20px 24px }`).
    public static let screenInsetBottom: CGFloat = 24

    /// The mocked screens' page insets: 10 pt top, 20 pt sides, 24 pt
    /// bottom (the HTML `.appbody` padding).
    public static var pageInsets: EdgeInsets {
        EdgeInsets(
            top: screenInsetTop,
            leading: screenInset,
            bottom: screenInsetBottom,
            trailing: screenInset
        )
    }

    /// Card content padding.
    public static let cardPadding: CGFloat = 16

    /// Card corner radius.
    public static let cardRadius: CGFloat = 22

    /// Vertical gap between cards.
    public static let cardGap: CGFloat = 14

    /// Gap between quick-stat tiles.
    public static let tileGap: CGFloat = 12

    /// Quick-stat tile corner radius.
    public static let tileRadius: CGFloat = 22

    /// Vertical gap between page sections (HTML `.card { margin-bottom:
    /// 14px }` — cards sit 14 pt apart).
    public static let sectionGap: CGFloat = 14

    /// Readiness banner corner radius (HTML `.opt-banner {
    /// border-radius: 16px }`).
    public static let bannerRadius: CGFloat = 16

    /// Minimum status pill / chip height.
    public static let pillHeight: CGFloat = 24

    /// Readiness gauge outer size.
    public static let gaugeSize: CGFloat = 118

    /// Readiness gauge stroke width. The documented fixed geometry of the
    /// ring gauges (`GaugeRingView` and `GoalGaugeView`'s outer arc):
    /// hairline track + `Circle().trim` arc with round line caps,
    /// rotated −90 degrees, at a 118 pt gauge size with a 10 pt stroke.
    public static let gaugeStroke: CGFloat = 10

    /// Goal gauge inner (steps) arc stroke width, concentric inside the
    /// outer 10 pt arc.
    public static let goalGaugeInnerStroke: CGFloat = 7

    /// The gap between the goal gauge's visible ring bands: the HTML
    /// draws the outer arc at radius 54 (band 49-59) and the inner arc at
    /// radius 39.5 (band 36-43), leaving 6 pt between the bands.
    public static let goalGaugeInnerGap: CGFloat = 6

    /// Sparkline drawing height.
    public static let sparkHeight: CGFloat = 30
}

extension View {
    /// The HTML card shadow (`--shadow: 0 1px 2px rgba(13, 24, 22,
    /// 0.05)`): a 1 pt-down, 2 pt-radius 5 % ink wash in light mode and
    /// no shadow in dark mode (the HTML dark theme sets `--shadow:
    /// none`). Shared by the card surfaces, the sync chip and the
    /// date-nav buttons.
    func vitalCardShadow() -> some View {
        modifier(VitalCardShadowModifier())
    }
}

/// The color-scheme-aware body of `vitalCardShadow`.
private struct VitalCardShadowModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content.shadow(
            color: colorScheme == .dark ? .clear : VitalPalette.ink.opacity(0.05),
            radius: 2,
            x: 0,
            y: 1
        )
    }
}
