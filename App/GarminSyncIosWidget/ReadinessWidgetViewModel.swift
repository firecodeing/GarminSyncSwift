import Domain
import Foundation
import Presentation
import SwiftUI

/// Presentation logic for the readiness widget: maps a timeline entry to the
/// display state the view renders. The view only lays out; every text, color,
/// and label decision lives here.
///
/// The widget palette lives here with the band mapping so the view and the
/// unit tests share one source of colors.
struct ReadinessWidgetViewModel {
    let entry: ReadinessEntry

    /// Widget-local palette: light text and bright band colors on a dark
    /// instrument face, legible on any wallpaper in both appearances.
    enum WidgetPalette {
        static let faceTop = Color(red: 0x2A / 255, green: 0x2A / 255, blue: 0x2E / 255)
        static let faceBottom = Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255)
        static let labelPrimary = Color.white
        static let labelSecondary = Color(red: 0x98 / 255, green: 0x98 / 255, blue: 0x9D / 255)
        static let ready = Color(red: 0x30 / 255, green: 0xD1 / 255, blue: 0x58 / 255)
        static let moderate = Color(red: 0xFF / 255, green: 0xD6 / 255, blue: 0x0A / 255)
        static let recover = Color(red: 0xFF / 255, green: 0x45 / 255, blue: 0x3A / 255)
    }

    /// The medium family's gauge accents, reused from the app palette so the
    /// widget's arcs match the dashboard gauge. The view renders the gauge in
    /// the dark color scheme so these dynamic tokens resolve their dark
    /// variants on the instrument face.
    enum ActivityPalette {
        /// The active-energy (outer arc) accent.
        static let activeEnergy = VitalPalette.battery
        /// The steps (inner arc) accent.
        static let steps = VitalPalette.energy
        /// The legend text color on the dark instrument face.
        static let legend = VitalPalette.ink2
    }

    /// Everything the view needs to render one widget appearance.
    enum DisplayState {
        /// A computed score: text, band color and label, and the five
        /// component sub-score rows for the medium family.
        case score(
            scoreText: String,
            bandColor: Color,
            bandLabel: String,
            components: [(label: String, value: Int)]
        )
        /// No computable readiness: a title and a hint directing the user.
        case placeholder(title: String, hint: String)
    }

    /// What the medium family renders: the double goal gauge replaces the
    /// readiness score (D2), with active energy on the outer arc and steps on
    /// the inner arc (D1). Without activity data the placeholder renders so
    /// the user is directed to set up or sync.
    enum MediumDisplayState {
        /// The gauge values and legend strings. Nil values render empty
        /// gauge tracks and em-dash legends — never fabricated numbers.
        case activityGauge(
            activeEnergy: Int?,
            steps: Int?,
            activeEnergyLegend: String,
            stepsLegend: String
        )
        /// No computable readiness: a title and a hint directing the user.
        case placeholder(title: String, hint: String)
    }

    /// Maps the entry to what the view renders.
    var displayState: DisplayState {
        guard let readiness = entry.readiness else {
            return .placeholder(title: placeholderTitle, hint: placeholderHint)
        }
        return .score(
            scoreText: "\(readiness.score)",
            bandColor: Self.bandColor(readiness.band),
            bandLabel: Self.bandLabel(readiness.band),
            components: Self.components(for: readiness)
        )
    }

    /// Combined accessibility label summarizing the score and its band
    /// (R2.5); the placeholder title and hint when there is no computable
    /// readiness.
    var accessibilityLabel: String {
        guard let readiness = entry.readiness else {
            return "\(placeholderTitle) \(placeholderHint)"
        }
        return String(
            format: NSLocalizedString(
                "Training readiness %d of 100, %@",
                comment: "Readiness ring accessibility label"
            ),
            readiness.score,
            Self.bandLabel(readiness.band)
        )
    }

    /// Maps the entry to what the medium family renders (D2): the double
    /// gauge with today's totals whenever activity data exists —
    /// regardless of readiness — or the placeholder when today has no
    /// activity data to draw.
    var mediumDisplayState: MediumDisplayState {
        guard entry.activity != nil else {
            return .placeholder(title: placeholderTitle, hint: placeholderHint)
        }
        return .activityGauge(
            activeEnergy: todaysActiveEnergy,
            steps: entry.activity?.steps,
            activeEnergyLegend: activeEnergyLegend,
            stepsLegend: stepsLegend
        )
    }

    /// What the small activity-gauge widget kind renders: the same gauge
    /// state as the medium readiness family — today's double goal gauge
    /// whenever activity data exists, otherwise the placeholder. The two
    /// widget kinds differ only in layout.
    var activityGaugeDisplayState: MediumDisplayState {
        mediumDisplayState
    }

    /// Combined accessibility label for the small activity-gauge widget
    /// kind: the same gauge reading as the medium family.
    var activityGaugeAccessibilityLabel: String {
        mediumAccessibilityLabel
    }

    /// Today's active energy in whole kilocalories, or nil when today has no
    /// total — the same rounding as the app's dashboard gauge.
    private var todaysActiveEnergy: Int? {
        guard let activeCalories = entry.activity?.activeCalories else { return nil }
        return Int(activeCalories.rounded())
    }

    /// The gauge's active-energy legend, e.g. "612 of 700 kcal"; an em dash
    /// when today has no total — the same string as the app's dashboard.
    private var activeEnergyLegend: String {
        let value = todaysActiveEnergy.map { NumberFormatters.integer($0) } ?? "—"
        return String(
            format: NSLocalizedString(
                "%@ of %@ kcal",
                comment: "Goal gauge legend: active energy of the goal"
            ),
            value,
            NumberFormatters.integer(entry.goals?.activeEnergyGoal ?? ActivityGoals.activeEnergyCalories)
        )
    }

    /// The gauge's steps legend, e.g. "8,432 of 10,000 steps"; an em dash
    /// when today has no total — the same string as the app's dashboard.
    private var stepsLegend: String {
        let value = entry.activity?.steps.map { NumberFormatters.integer($0) } ?? "—"
        return String(
            format: NSLocalizedString(
                "%@ of %@ steps",
                comment: "Goal gauge legend: steps of the goal"
            ),
            value,
            NumberFormatters.integer(entry.goals?.stepsGoal ?? ActivityGoals.steps)
        )
    }

    /// Combined accessibility label for the medium family (D2): the gauge
    /// reading of both values against the shared goal constants whenever
    /// activity data exists — regardless of readiness; the placeholder
    /// title and hint when today has no activity data.
    var mediumAccessibilityLabel: String {
        guard entry.activity != nil else {
            return "\(placeholderTitle) \(placeholderHint)"
        }
        return GoalGaugeView.accessibilityValue(
            activeEnergy: todaysActiveEnergy,
            activeEnergyGoal: entry.goals?.activeEnergyGoal ?? ActivityGoals.activeEnergyCalories,
            steps: entry.activity?.steps,
            stepsGoal: entry.goals?.stepsGoal ?? ActivityGoals.steps
        )
    }

    /// Placeholder title: setup guidance when no watch is set up, otherwise a
    /// neutral heading while data collects.
    var placeholderTitle: String {
        switch entry.placeholder {
        case .setupRequired:
            return String(localized: "Set up in the app")
        case .collecting:
            return String(localized: "No readiness yet")
        }
    }

    /// Placeholder hint: where the user goes next for each placeholder state.
    var placeholderHint: String {
        switch entry.placeholder {
        case .setupRequired:
            return String(localized: "Connect your watch to see your readiness")
        case .collecting:
            return String(localized: "Sync your watch for readiness")
        }
    }

    /// Band → color mapping on the dark instrument face; pinned by widget
    /// unit tests.
    static func bandColor(_ band: ReadinessBand) -> Color {
        switch band {
        case .ready:
            return WidgetPalette.ready
        case .moderate:
            return WidgetPalette.moderate
        case .recover:
            return WidgetPalette.recover
        }
    }

    /// Band labels match the app strings (A10, R2.4).
    static func bandLabel(_ band: ReadinessBand) -> String {
        switch band {
        case .ready:
            return String(localized: "Ready")
        case .moderate:
            return String(localized: "Moderate")
        case .recover:
            return String(localized: "Recover")
        }
    }

    /// The five component sub-score rows with the app's labels (R1.3, R2.4),
    /// in display order.
    private static func components(for readiness: ReadinessScore) -> [(label: String, value: Int)] {
        [
            (String(localized: "HRV"), readiness.hrvSubScore),
            (String(localized: "Resting HR"), readiness.rhrSubScore),
            (String(localized: "Sleep"), readiness.sleepSubScore),
            (String(localized: "Load"), readiness.loadSubScore),
            (String(localized: "Recovery"), readiness.recoverySubScore),
        ]
    }
}
