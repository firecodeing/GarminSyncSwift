import CoreGraphics

/// Layout metrics for the Field Instrument redesign (Phase 0).
///
/// Unboxed clinical-instrument layout: a tight spacing scale, 16-point screen
/// insets, minimum row heights, capsule pills, and a fixed chart height.
public enum FieldLayout {
    /// Extra-small spacing.
    public static let spacing4: CGFloat = 4

    /// Small spacing.
    public static let spacing8: CGFloat = 8

    /// Compact spacing.
    public static let spacing12: CGFloat = 12

    /// Base spacing.
    public static let spacing16: CGFloat = 16

    /// Large spacing.
    public static let spacing24: CGFloat = 24

    /// Extra-large spacing.
    public static let spacing32: CGFloat = 32

    /// Inset applied to screen content edges.
    public static let screenInset: CGFloat = 16

    /// Top inset applied above the scan screen state content (covers the
    /// root navigation stack, the settings push, and the change-device
    /// sheet, which has no navigation bar).
    public static let screenTopInset: CGFloat = 32

    /// Vertical gap between sections.
    public static let sectionGap: CGFloat = 24

    /// Minimum height of a metric row.
    public static let rowMinHeight: CGFloat = 56

    /// Height of a capsule status pill. Capsules are fully rounded, so their
    /// corner radius is half the pill height.
    public static let pillHeight: CGFloat = 28

    /// Corner radius of a capsule pill.
    public static let capsuleCornerRadius: CGFloat = pillHeight / 2

    /// Plot height of charts.
    public static let chartHeight: CGFloat = 200
}
