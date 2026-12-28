import SwiftUI
import Testing
import UIKit
@testable import Domain
@testable import Presentation

/// Verifies every `VitalType` style resolves to the system font at the
/// mockup's size and weight (AC-T2): each style must render text with
/// exactly the metrics of the matching `Font.system(size:weight:)`
/// reference — a custom or unresolved font face (e.g. a leftover IBM
/// Plex name) renders different metrics and fails — and the Dynamic
/// Type path must scale each size relative to its matching text style.
@MainActor
struct VitalTypeTests {
    /// The styles with their mockup sizes and weights, and the text
    /// style each scales relative to.
    private static let styles: [(name: String, font: Font, size: CGFloat, weight: Font.Weight)] = [
        ("hero", VitalType.hero, 28, .bold),
        ("screenTitle", VitalType.screenTitle, 24, .bold),
        ("cardValue", VitalType.cardValue, 26, .bold),
        ("tileValue", VitalType.tileValue, 22, .bold),
        ("statValue", VitalType.statValue, 18, .bold),
        ("gaugeUnit", VitalType.gaugeUnit, 9, .semibold),
        ("gaugeRingLabel", VitalType.gaugeRingLabel, 9, .bold),
        ("metric", VitalType.metric, 15, .semibold),
        ("bodyText", VitalType.bodyText, 15, .regular),
        ("takeaway", VitalType.takeaway, 13, .regular),
        ("unit", VitalType.unit, 13, .semibold),
        ("pill", VitalType.pill, 12, .bold),
        ("caption", VitalType.caption, 12, .semibold),
        ("bannerScore", VitalType.bannerScore, 40, .bold),
        ("bannerTakeaway", VitalType.bannerTakeaway, 11, .regular),
        ("navDate", VitalType.navDate, 15, .bold),
        ("statLabel", VitalType.statLabel, 11, .semibold),
        ("annotationLabel", VitalType.annotationLabel, 10, .bold),
        ("chartTick", VitalType.chartTick, 10, .semibold),
        ("axisTick", VitalType.axisTick, 9, .semibold),
        ("chartTooltip", VitalType.chartTooltip, 11, .semibold),
    ]

    @Test
    func everyStyleRendersWithSystemFontMetrics() throws {
        for style in Self.styles {
            let vitalWidth = try #require(renderedWidth(of: style.font))
            let referenceWidth = try #require(
                renderedWidth(of: Font.system(size: style.size, weight: style.weight))
            )
            #expect(
                abs(vitalWidth - referenceWidth) < 0.5,
                "\(style.name) width \(vitalWidth) does not match the system reference \(referenceWidth)"
            )
        }
    }

    @Test
    func sizesScaleRelativeToTheirTextStyle() throws {
        for (size, textStyle) in [
            (28.0, UIFont.TextStyle.title1),
            (18.0, UIFont.TextStyle.body),
            (40.0, UIFont.TextStyle.largeTitle),
            (11.0, UIFont.TextStyle.caption2),
            (15.0, UIFont.TextStyle.subheadline),
        ] {
            let defaultSize = VitalType.scaledValue(
                for: size,
                style: textStyle,
                traits: UITraitCollection(preferredContentSizeCategory: .large)
            )
            let accessibleSize = VitalType.scaledValue(
                for: size,
                style: textStyle,
                traits: UITraitCollection(
                    preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge
                )
            )
            #expect(abs(defaultSize - size) < 0.01)
            #expect(accessibleSize > size)
        }
    }

    /// Renders a fixed string in the font and returns the drawn width in
    /// points; nil when the font fails to draw.
    private func renderedWidth(of font: Font) -> CGFloat? {
        let renderer = ImageRenderer(
            content: Text("Hamburgefonstiv 0123")
                .font(font)
                .fixedSize()
        )
        renderer.proposedSize = ProposedViewSize(width: 2000, height: 200)
        guard let image = renderer.uiImage else {
            return nil
        }
        return image.size.width
    }
}
