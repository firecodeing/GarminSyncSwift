import SwiftUI
import UIKit

/// Vital design-system typography. System font only (SF Pro) — the
/// mockup's explicit choice; no custom font is bundled or referenced, and
/// `VitalTypeTests` locks that every style resolves to a system font.
///
/// Every style is a system font at the mockup's point size, scaled with
/// Dynamic Type relative to the matching `UIFont.TextStyle` via
/// `UIFontMetrics`, so accessibility sizes grow each style the same way
/// its reference text style grows. Data values additionally apply
/// `.monospacedDigit()` at their call sites (tabular numerals on every
/// data value per the mockup).
public enum VitalType {
    /// Hero values and greetings: 28 pt bold, scaling with `.title`.
    public static var hero: Font {
        scaled(28, relativeTo: .title1, weight: .bold)
    }

    /// Screen titles: 24 pt bold, scaling with `.title2`.
    public static var screenTitle: Font {
        scaled(24, relativeTo: .title2, weight: .bold)
    }

    /// Card headline values: 26 pt bold, scaling with `.title3`.
    public static var cardValue: Font {
        scaled(26, relativeTo: .title3, weight: .bold)
    }

    /// Quick-stat tile values: 22 pt bold, scaling with `.headline`.
    public static var tileValue: Font {
        scaled(22, relativeTo: .headline, weight: .bold)
    }

    /// Stat row values: 18 pt bold, scaling with `.body`.
    public static var statValue: Font {
        scaled(18, relativeTo: .body, weight: .bold)
    }

    /// Goal gauge unit captions: 9 pt semibold, scaling with `.caption2`
    /// (HTML goal gauge center unit, `font-size: 9; font-weight: 600`).
    public static var gaugeUnit: Font {
        scaled(9, relativeTo: .caption2, weight: .semibold)
    }

    /// Goal gauge legend ring labels: 9 pt bold, scaling with `.caption2`
    /// (PR #53 legend labels, uppercased with tracking at the call site).
    public static var gaugeRingLabel: Font {
        scaled(9, relativeTo: .caption2, weight: .bold)
    }

    /// Metric labels: 15 pt semibold, scaling with `.subheadline`.
    public static var metric: Font {
        scaled(15, relativeTo: .subheadline, weight: .semibold)
    }

    /// Body text: 15 pt regular, scaling with `.subheadline`.
    public static var bodyText: Font {
        scaled(15, relativeTo: .subheadline, weight: .regular)
    }

    /// Takeaway lines: 13 pt regular, scaling with `.footnote`.
    public static var takeaway: Font {
        scaled(13, relativeTo: .footnote, weight: .regular)
    }

    /// Units next to values: 13 pt semibold, scaling with `.footnote`.
    public static var unit: Font {
        scaled(13, relativeTo: .footnote, weight: .semibold)
    }

    /// Status pill text: 12 pt bold, scaling with `.caption`.
    public static var pill: Font {
        scaled(12, relativeTo: .caption1, weight: .bold)
    }

    /// Small captions and chips: 12 pt semibold, scaling with `.caption2`.
    public static var caption: Font {
        scaled(12, relativeTo: .caption2, weight: .semibold)
    }

    /// Readiness banner score: 40 pt bold, scaling with `.largeTitle`
    /// (HTML `.opt-banner-score { font-size: 40px }`); data values apply
    /// `.monospacedDigit()` at the call site.
    public static var bannerScore: Font {
        scaled(40, relativeTo: .largeTitle, weight: .bold)
    }

    /// Readiness banner takeaway: 11 pt regular, scaling with
    /// `.caption2` (HTML banner takeaway 11 px, rendered white at 90%
    /// opacity).
    public static var bannerTakeaway: Font {
        scaled(11, relativeTo: .caption2, weight: .regular)
    }

    /// Date navigation label: 15 pt bold, scaling with `.subheadline`
    /// (HTML `.date-nav .dn-label`).
    public static var navDate: Font {
        scaled(15, relativeTo: .subheadline, weight: .bold)
    }

    /// Stat-row labels and units: 11 pt semibold, scaling with
    /// `.caption2` (HTML `.stat-cell .s-label`/`.s-unit`,
    /// `font-size: 11px; font-weight: 600`).
    public static var statLabel: Font {
        scaled(11, relativeTo: .caption2, weight: .semibold)
    }

    /// Chart low/peak annotations: 10 pt bold, scaling with `.caption2`
    /// (HTML `drawHrCurve` dot labels, `font-size: 10; font-weight:
    /// 700`).
    public static var annotationLabel: Font {
        scaled(10, relativeTo: .caption2, weight: .bold)
    }

    /// Chart tick labels: 10 pt semibold, scaling with `.caption2` (the
    /// HTML stage-strip time ticks, week day letters, HRV gauge
    /// captions and HR curve time labels, all `font-size: 10;
    /// font-weight: 600`).
    public static var chartTick: Font {
        scaled(10, relativeTo: .caption2, weight: .semibold)
    }

    /// Trend-chart axis labels: 9 pt semibold, scaling with
    /// `.caption2` (HTML `#hr-trend` y/x labels, `font-size: 9;
    /// font-weight: 600`).
    public static var axisTick: Font {
        scaled(9, relativeTo: .caption2, weight: .semibold)
    }

    /// Chart selection tooltip: 11 pt semibold, scaling with
    /// `.caption2` (HTML `.chart-tip`, `font-size: 11; font-weight:
    /// 600`).
    public static var chartTooltip: Font {
        scaled(11, relativeTo: .caption2, weight: .semibold)
    }

    // MARK: Helpers

    /// The large-display letter tracking (HTML `letter-spacing:
    /// -0.02em` on `.hello`, `.title`, `.value`): the em value times
    /// the style's mockup point size.
    public static func displayTracking(forSize size: CGFloat) -> CGFloat {
        -0.02 * size
    }

    /// A system font at `size` scaled with Dynamic Type the way `style`
    /// scales: at the default content size the value passes through
    /// unchanged, and accessibility sizes grow it relative to the style's
    /// reference size. Computed on every access so live Dynamic Type
    /// changes are picked up on the next render.
    private static func scaled(
        _ size: CGFloat,
        relativeTo style: UIFont.TextStyle,
        weight: Font.Weight
    ) -> Font {
        Font.system(size: scaledValue(for: size, style: style), weight: weight)
    }

    /// The Dynamic-Type-scaled point size for a mockup size relative to a
    /// text style, under an explicit trait collection. Internal so
    /// `VitalTypeTests` can verify the relative scaling with synthetic
    /// content size categories.
    static func scaledValue(
        for size: CGFloat,
        style: UIFont.TextStyle,
        traits: UITraitCollection
    ) -> CGFloat {
        UIFontMetrics(forTextStyle: style).scaledValue(for: size, compatibleWith: traits)
    }

    /// The Dynamic-Type-scaled point size under the current content size.
    private static func scaledValue(for size: CGFloat, style: UIFont.TextStyle) -> CGFloat {
        UIFontMetrics(forTextStyle: style).scaledValue(for: size)
    }
}
