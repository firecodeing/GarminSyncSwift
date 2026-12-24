import Foundation
import SQLiteData
import SwiftUI
import Testing
import UIKit
@testable import Domain

/// R2.1 band → color mapping (pinned against the widget's bright band colors
/// on the dark instrument face), R2.4 band labels, R2.5 accessibility label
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
    func readyBandUsesBrightGreen() {
        let expected = Color(red: 0x30 / 255, green: 0xD1 / 255, blue: 0x58 / 255)
        #expect(sameColor(ReadinessWidgetView.bandColor(.ready), expected))
    }

    @Test
    func moderateBandUsesBrightAmber() {
        let expected = Color(red: 0xFF / 255, green: 0xD6 / 255, blue: 0x0A / 255)
        #expect(sameColor(ReadinessWidgetView.bandColor(.moderate), expected))
    }

    @Test
    func recoverBandUsesBrightRed() {
        let expected = Color(red: 0xFF / 255, green: 0x45 / 255, blue: 0x3A / 255)
        #expect(sameColor(ReadinessWidgetView.bandColor(.recover), expected))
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

        #expect(
            ReadinessWidgetView.accessibilityLabel(for: entry)
                == "No readiness yet Sync your watch for readiness"
        )
    }

    @Test
    func accessibilityLabelDirectsToAppSetupWithoutDevice() {
        let entry = ReadinessEntry(date: Date(), readiness: nil, placeholder: .setupRequired)

        #expect(
            ReadinessWidgetView.accessibilityLabel(for: entry)
                == "Set up in the app Connect your watch to see your readiness"
        )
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
