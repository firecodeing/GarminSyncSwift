import Domain
import Foundation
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

    /// Combined accessibility label in the same format as `ReadinessRingView`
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
