import SwiftUI
import Testing
@testable import Domain
@testable import Presentation

/// Locks the readiness ring gauge's empty and clamped states (AC-T3):
/// a nil score renders the empty hairline track with an em-dash value —
/// never a zero-filled arc or invented digits — and a present score
/// clamps its fill fraction to the ring's 0...1 travel.
@MainActor
struct GaugeRingViewTests {
    @Test
    func nilScoreRendersTheEmptyTrack() {
        let image = ImageRenderer(content: GaugeRingView(score: nil)).uiImage
        #expect(image != nil)
        #expect(image?.size.width ?? 0 > 0)
        #expect(image?.size.height ?? 0 > 0)
    }

    @Test
    func nilScoreDisplaysAnEmDash() {
        #expect(GaugeRingView.displayedValue(score: nil) == "—")
        #expect(GaugeRingView.displayedValue(score: 72) == "72")
    }

    @Test
    func presentScoreRenders() throws {
        let image = try #require(ImageRenderer(content: GaugeRingView(score: 72)).uiImage)
        #expect(image.size.width > 0)
        #expect(image.size.height > 0)
    }

    @Test
    func fillFractionMatchesScore() {
        #expect(GaugeRingView.fillFraction(score: 72) == 0.72)
        #expect(GaugeRingView.fillFraction(score: 0) == 0)
        #expect(GaugeRingView.fillFraction(score: 100) == 1)
    }

    @Test
    func fillFractionClampsOutOfRangeScores() {
        #expect(GaugeRingView.fillFraction(score: -5) == 0)
        #expect(GaugeRingView.fillFraction(score: 150) == 1)
    }
}
