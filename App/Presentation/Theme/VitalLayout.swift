import SwiftUI

/// Vital design-system layout metrics, from the approved mockup
/// (`design/health-app-redesign.html`).
public enum VitalLayout {
    /// Horizontal page inset.
    public static let screenInset: CGFloat = 20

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

    /// Vertical gap between page sections.
    public static let sectionGap: CGFloat = 24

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

    /// Sparkline drawing height.
    public static let sparkHeight: CGFloat = 30
}
