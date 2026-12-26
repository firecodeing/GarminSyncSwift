import Foundation
import Presentation
import SQLiteData
import SwiftUI
import Testing
import UIKit
@testable import Domain

/// R2.1 band → color mapping (pinned against the widget's bright band colors
/// on the dark instrument face), R2.4 band labels, R2.5 accessibility label
/// format, the view model's display state mapping, and the R1.2 entry mapping
/// (score vs placeholder). The medium family's double gauge (D1 active
/// energy + steps, D2 replacing the readiness score) is pinned by the
/// `medium*` tests: today-only entry selection, legend strings,
/// accessibility labels, and the setup-required placeholder.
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

    // MARK: - Medium double gauge (D1 active energy + steps, D2 replaces score)

    /// Today's activity total fixture with the dashboard gauge's example
    /// values, plus the rounded-energy case (612.4 kcal → 612).
    private func makeActivity(
        date: Date,
        steps: Int? = 8_432,
        activeCalories: Double? = 612.4
    ) -> DailyActivityTotal {
        DailyActivityTotal(date: date, steps: steps, calories: nil, activeCalories: activeCalories)
    }

    @Test
    func todaysActivitySelectionPicksOnlyTheCurrentDay() {
        let calendar = Calendar.current
        let now = Date()
        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let yesterdaysTotal = DailyActivityTotal(date: yesterday, steps: 999, calories: nil, activeCalories: 100)
        let todaysTotal = makeActivity(date: today)

        #expect(ReadinessTimelineProvider.todaysActivity(in: [yesterdaysTotal, todaysTotal], now: now) == todaysTotal)
    }

    @Test
    func todaysActivitySelectionHasNoPreviousDayFallback() {
        let calendar = Calendar.current
        let now = Date()
        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let yesterdaysTotal = DailyActivityTotal(date: yesterday, steps: 999, calories: nil, activeCalories: 100)

        #expect(ReadinessTimelineProvider.todaysActivity(in: [yesterdaysTotal], now: now) == nil)
    }

    @Test
    func providerEntryCarriesTodaysActivity() {
        let now = Date()
        let activity = makeActivity(date: Calendar.current.startOfDay(for: now))
        let entry = ReadinessTimelineProvider.entry(from: makeScore(86), now: now, activity: activity)

        #expect(entry.activity == activity)
    }

    @Test
    func mediumDisplayStateMapsTodaysTotalsAndLegends() {
        let now = Date()
        let entry = ReadinessEntry(
            date: now,
            readiness: makeScore(86),
            activity: makeActivity(date: Calendar.current.startOfDay(for: now))
        )
        let viewModel = ReadinessWidgetViewModel(entry: entry)

        guard
            case .activityGauge(let activeEnergy, let steps, let activeEnergyLegend, let stepsLegend) =
            viewModel.mediumDisplayState else
        {
            Issue.record("Expected an activity gauge display state")
            return
        }
        #expect(activeEnergy == 612)
        #expect(steps == 8_432)
        // NumberFormatter follows the current locale, so derive the expected
        // grouped values through the same shared formatter.
        #expect(activeEnergyLegend == "\(NumberFormatters.integer(612)) of \(NumberFormatters.integer(700)) kcal")
        #expect(stepsLegend == "\(NumberFormatters.integer(8_432)) of \(NumberFormatters.integer(10_000)) steps")
    }

    @Test
    func mediumWithoutTodaysActivityKeepsThePlaceholder() {
        let entry = ReadinessEntry(date: Date(), readiness: makeScore(86))
        let viewModel = ReadinessWidgetViewModel(entry: entry)

        guard case .placeholder(let title, let hint) = viewModel.mediumDisplayState else {
            Issue.record("Expected a placeholder display state")
            return
        }
        #expect(title == "No readiness yet")
        #expect(hint == "Sync your watch for readiness")
        #expect(viewModel.mediumAccessibilityLabel == "\(title) \(hint)")
    }

    @Test
    func mediumShowsTheActivityGaugeWithoutReadiness() {
        let now = Date()
        let entry = ReadinessEntry(
            date: now,
            readiness: nil,
            activity: makeActivity(date: Calendar.current.startOfDay(for: now))
        )
        let viewModel = ReadinessWidgetViewModel(entry: entry)

        guard
            case .activityGauge(let activeEnergy, let steps, let activeEnergyLegend, let stepsLegend) =
            viewModel.mediumDisplayState else
        {
            Issue.record("Expected an activity gauge display state")
            return
        }
        #expect(activeEnergy == 612)
        #expect(steps == 8_432)
        #expect(activeEnergyLegend == "\(NumberFormatters.integer(612)) of \(NumberFormatters.integer(700)) kcal")
        #expect(stepsLegend == "\(NumberFormatters.integer(8_432)) of \(NumberFormatters.integer(10_000)) steps")

        let energy = NumberFormatters.integer(612)
        let stepsText = NumberFormatters.integer(8_432)
        #expect(
            viewModel.mediumAccessibilityLabel
                == "Active energy \(energy) of \(NumberFormatters.integer(700)) kcal; "
                + "steps \(stepsText) of \(NumberFormatters.integer(10_000))"
        )
    }

    @Test
    func mediumAccessibilityLabelReadsBothGoals() {
        let now = Date()
        let entry = ReadinessEntry(
            date: now,
            readiness: makeScore(86),
            activity: makeActivity(date: Calendar.current.startOfDay(for: now))
        )
        let viewModel = ReadinessWidgetViewModel(entry: entry)

        let energy = NumberFormatters.integer(612)
        let steps = NumberFormatters.integer(8_432)
        #expect(
            viewModel.mediumAccessibilityLabel
                == "Active energy \(energy) of \(NumberFormatters.integer(700)) kcal; "
                + "steps \(steps) of \(NumberFormatters.integer(10_000))"
        )
    }

    @Test
    func mediumWithoutReadinessKeepsSetupPlaceholder() {
        let entry = ReadinessEntry(date: Date(), readiness: nil, placeholder: .setupRequired)
        let viewModel = ReadinessWidgetViewModel(entry: entry)

        guard case .placeholder(let title, let hint) = viewModel.mediumDisplayState else {
            Issue.record("Expected a placeholder display state")
            return
        }
        #expect(title == "Set up in the app")
        #expect(hint == "Connect your watch to see your readiness")
        #expect(viewModel.mediumAccessibilityLabel == "\(title) \(hint)")
    }
}
