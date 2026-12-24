import Foundation
import Presentation
import SQLiteData
import SwiftUI
import Testing
import UIKit
@testable import Domain

/// R2.1 band → color mapping (pinned against the `FieldPalette` tokens
/// `ReadinessRingView` uses), R2.4 band labels, R2.5 accessibility label
/// format, and the R1.2 entry mapping (score vs placeholder).
struct ReadinessWidgetViewTests {
    private func makeScore(_ score: Int) -> ReadinessScore {
        ReadinessScore(
            score: score,
            hrvSubScore: 90,
            rhrSubScore: 70,
            sleepSubScore: 80,
            loadSubScore: 100,
            recoverySubScore: 100
        )
    }

    /// Resolves a SwiftUI color to its UIKit components in the current
    /// appearance so two palette tokens can be compared.
    private func components(of color: Color) -> (Double, Double, Double, Double) {
        let uiColor = UIColor(color)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return (red, green, blue, alpha)
    }

    private func sameColor(_ lhs: Color, _ rhs: Color) -> Bool {
        components(of: lhs) == components(of: rhs)
    }

    @Test
    func readyBandUsesPaletteGreen() {
        #expect(sameColor(ReadinessWidgetView.bandColor(.ready), FieldPalette.green))
    }

    @Test
    func moderateBandUsesPaletteAmber() {
        #expect(sameColor(ReadinessWidgetView.bandColor(.moderate), FieldPalette.amber))
    }

    @Test
    func recoverBandUsesPaletteRed() {
        #expect(sameColor(ReadinessWidgetView.bandColor(.recover), FieldPalette.red))
    }

    @Test
    func bandLabelsMatchAppStrings() {
        #expect(ReadinessWidgetView.bandLabel(.ready) == "Ready")
        #expect(ReadinessWidgetView.bandLabel(.moderate) == "Moderate")
        #expect(ReadinessWidgetView.bandLabel(.recover) == "Recover")
    }

    @Test
    func accessibilityLabelCombinesScoreAndBand() {
        let entry = ReadinessEntry(date: Date(), readiness: makeScore(86))

        #expect(ReadinessWidgetView.accessibilityLabel(for: entry) == "Training readiness 86 of 100, Ready")
    }

    @Test
    func accessibilityLabelIsPlaceholderWithoutReadiness() {
        let entry = ReadinessEntry(date: Date(), readiness: nil)

        #expect(ReadinessWidgetView.accessibilityLabel(for: entry) == "Sync your watch for readiness")
    }

    @Test
    func populatedReadinessProducesScoreEntry() {
        let score = makeScore(86)
        let entry = ReadinessTimelineProvider.entry(from: score, now: Date())

        #expect(entry.readiness == score)
    }

    @Test
    func absentReadinessProducesPlaceholderEntry() {
        let entry = ReadinessTimelineProvider.entry(from: nil, now: Date())

        #expect(entry.readiness == nil)
    }
}
