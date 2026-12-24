import Foundation
import SQLiteData
import SwiftUI
import Testing
import UIKit
@testable import Domain

/// R2.1 band → color mapping (pinned against the widget's bright band colors
/// on the dark instrument face), R2.4 band labels, R2.5 accessibility label
/// format, the view model's display state mapping, and the R1.2 entry mapping
/// (score vs placeholder).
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
        #expect(sameColor(ReadinessWidgetViewModel.bandColor(.ready), expected))
    }

    @Test
    func moderateBandUsesBrightAmber() {
        let expected = Color(red: 0xFF / 255, green: 0xD6 / 255, blue: 0x0A / 255)
        #expect(sameColor(ReadinessWidgetViewModel.bandColor(.moderate), expected))
    }

    @Test
    func recoverBandUsesBrightRed() {
        let expected = Color(red: 0xFF / 255, green: 0x45 / 255, blue: 0x3A / 255)
        #expect(sameColor(ReadinessWidgetViewModel.bandColor(.recover), expected))
    }

    @Test
    func bandLabelsMatchAppStrings() {
        #expect(ReadinessWidgetViewModel.bandLabel(.ready) == "Ready")
        #expect(ReadinessWidgetViewModel.bandLabel(.moderate) == "Moderate")
        #expect(ReadinessWidgetViewModel.bandLabel(.recover) == "Recover")
    }

    @Test
    func accessibilityLabelCombinesScoreAndBand() {
        let entry = ReadinessEntry(date: Date(), readiness: makeScore(86))

        #expect(
            ReadinessWidgetViewModel(entry: entry).accessibilityLabel
                == "Training readiness 86 of 100, Ready"
        )
    }

    @Test
    func accessibilityLabelIsPlaceholderWithoutReadiness() {
        let entry = ReadinessEntry(date: Date(), readiness: nil)

        #expect(
            ReadinessWidgetViewModel(entry: entry).accessibilityLabel
                == "No readiness yet Sync your watch for readiness"
        )
    }

    @Test
    func accessibilityLabelDirectsToAppSetupWithoutDevice() {
        let entry = ReadinessEntry(date: Date(), readiness: nil, placeholder: .setupRequired)

        #expect(
            ReadinessWidgetViewModel(entry: entry).accessibilityLabel
                == "Set up in the app Connect your watch to see your readiness"
        )
    }

    @Test
    func scoreDisplayStateIncludesFiveComponentRows() {
        let entry = ReadinessEntry(date: Date(), readiness: makeScore(86))
        let viewModel = ReadinessWidgetViewModel(entry: entry)

        guard case .score(let scoreText, _, let bandLabel, let components) = viewModel.displayState else {
            Issue.record("Expected a score display state")
            return
        }
        #expect(scoreText == "86")
        #expect(bandLabel == "Ready")
        #expect(components.count == 5)
        #expect(components.map { $0.label } == ["HRV", "Resting HR", "Sleep", "Load", "Recovery"])
        #expect(components.map { $0.value } == [90, 70, 80, 100, 100])
    }

    @Test
    func placeholderDisplayStateCarriesTitleAndHint() {
        let entry = ReadinessEntry(date: Date(), readiness: nil, placeholder: .setupRequired)
        let viewModel = ReadinessWidgetViewModel(entry: entry)

        guard case .placeholder(let title, let hint) = viewModel.displayState else {
            Issue.record("Expected a placeholder display state")
            return
        }
        #expect(title == "Set up in the app")
        #expect(hint == "Connect your watch to see your readiness")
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
