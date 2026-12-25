import SwiftUI
import Testing
import UIKit
@testable import Domain
@testable import Presentation

/// Locks the readiness banner's white-on-gradient contrast (plan
/// section 5.1 item 3, section 9): the gradient endpoints resolve from
/// `VitalPalette.ready` and `VitalPalette.sleepDeep` — the teal stop
/// darkened toward black (hue-preserving, token-derived), never a
/// hardcoded hex — and white text reaches >= 4.5:1 for the takeaway
/// and label text and >= 3:1 for the large score in both appearances.
/// The stops must also stay far enough apart that the gradient reads
/// as the HTML's teal-to-indigo banner instead of a flat card.
/// Also locks the nil-score state (AC-R1c): the banner renders its
/// collecting-baseline state without trapping.
@MainActor
struct ReadinessBannerContrastTests {
    @Test
    func lightGradientStopsHoldWhiteTextContrast() {
        assertStopsHoldWhiteTextContrast(scheme: .light)
    }

    @Test
    func darkGradientStopsHoldWhiteTextContrast() {
        assertStopsHoldWhiteTextContrast(scheme: .dark)
    }

    /// The two stops must be visibly distinct in both appearances, so
    /// the banner renders as a gradient — never as a flat card.
    @Test
    func gradientStopsStayVisiblyDistinct() throws {
        for scheme in [ColorScheme.light, .dark] {
            let stops = ReadinessBanner.gradientStops(for: scheme)
            let start = try #require(components(of: stops[0]))
            let end = try #require(components(of: stops[1]))
            let distance = (
                (start.red - end.red) * (start.red - end.red)
                    + (start.green - end.green) * (start.green - end.green)
                    + (start.blue - end.blue) * (start.blue - end.blue)
            ).squareRoot()
            #expect(
                distance >= 0.15,
                "gradient stops too close (distance \(distance)) — the banner would read as flat"
            )
        }
    }

    /// Both gradient stops — the darkened teal start and the sleepDeep
    /// end — must hold the small-text floor (4.5:1) against white in
    /// the given appearance; the large-score floor (3:1) follows.
    private func assertStopsHoldWhiteTextContrast(scheme: ColorScheme) {
        let stops = ReadinessBanner.gradientStops(for: scheme)
        #expect(stops.count == 2)
        for stop in stops {
            let ratio = whiteContrast(of: stop)
            #expect(
                ratio >= ReadinessBanner.smallTextContrastFloor,
                "gradient stop white contrast \(ratio) < 4.5"
            )
            #expect(
                ratio >= ReadinessBanner.largeTextContrastFloor,
                "gradient stop white contrast \(ratio) < 3"
            )
        }
    }

    @Test
    func gradientEndpointsAreTokenDerived() throws {
        // The end stop is exactly the resolved sleepDeep token; the
        // start stop lies component-wise on the ready -> black
        // darkening segment (a token-derived darkening, never a
        // hardcoded hex): each channel at or below the ready token's.
        let cases: [(ColorScheme, UIUserInterfaceStyle)] = [
            (.light, .light),
            (.dark, .dark),
        ]
        for (scheme, style) in cases {
            let stops = ReadinessBanner.gradientStops(for: scheme)
            let deep = try #require(components(of: VitalPalette.sleepDeep, style: style))
            let end = try #require(components(of: stops[1]))
            #expect(end.red == deep.red)
            #expect(end.green == deep.green)
            #expect(end.blue == deep.blue)
            let ready = try #require(components(of: VitalPalette.ready, style: style))
            let start = try #require(components(of: stops[0]))
            #expect(start.red >= 0)
            #expect(start.red <= ready.red + 0.001)
            #expect(start.green >= 0)
            #expect(start.green <= ready.green + 0.001)
            #expect(start.blue >= 0)
            #expect(start.blue <= ready.blue + 0.001)
        }
    }

    @Test
    func nilScoreRendersTheCollectingBaselineState() throws {
        let image = try #require(
            ImageRenderer(content: ReadinessBanner(score: nil, bandWord: nil, takeaway: nil)).uiImage
        )
        #expect(image.size.width > 0)
        #expect(image.size.height > 0)
    }

    @Test
    func scoredBannerRenders() throws {
        let image = try #require(
            ImageRenderer(
                content: ReadinessBanner(
                    score: 72,
                    bandWord: "Ready",
                    takeaway: "Training load is your strongest component."
                )
            ).uiImage
        )
        #expect(image.size.width > 0)
        #expect(image.size.height > 0)
    }

    @Test
    func bannerGeometryMatchesTheHtmlMockup() throws {
        // The HTML `.opt-banner` geometry: 16 pt corner radius and the
        // 40 pt banner score style.
        #expect(VitalLayout.bannerRadius == 16)
        let scoreWidth = try #require(renderedWidth(of: VitalType.bannerScore))
        let referenceWidth = try #require(
            renderedWidth(of: Font.system(size: 40, weight: .bold))
        )
        #expect(abs(scoreWidth - referenceWidth) < 0.5)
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

    // MARK: - Helpers

    /// WCAG 2.x contrast of pure white against a resolved color.
    private func whiteContrast(of color: UIColor) -> Double {
        guard let c = components(of: color) else { return 0 }
        let value = 0.2126 * linearize(c.red) + 0.7152 * linearize(c.green) + 0.0722 * linearize(c.blue)
        return 1.05 / (value + 0.05)
    }

    /// The sRGB components of a resolved UIColor.
    private func components(of color: UIColor) -> (red: Double, green: Double, blue: Double)? {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return nil }
        return (Double(red), Double(green), Double(blue))
    }

    /// Resolves a dynamic palette color for an appearance to its
    /// sRGB components.
    private func components(
        of color: Color,
        style: UIUserInterfaceStyle
    ) -> (red: Double, green: Double, blue: Double)? {
        let uiColor = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        return components(of: uiColor)
    }

    /// Linearizes one sRGB channel per the WCAG 2.x definition.
    private func linearize(_ channel: Double) -> Double {
        channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }
}
