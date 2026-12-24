import Domain
import Presentation
import SwiftUI
import WidgetKit

/// Home-screen stat for the Training Readiness Score in the Field Instrument
/// design system (R2): the score in the band color with the band label
/// (systemSmall), plus the five component sub-score rows (systemMedium, D3).
///
/// The widget renders as a dark instrument face with bright band colors
/// instead of `FieldPalette.surface`, which is near-white in light appearance
/// and reads as a blank card on the home screen. Layout metrics come from
/// `FieldLayout` and typography from `FieldType` (R2.3). Tapping opens the
/// app via `widgetURL` (A7); every failure state renders the placeholder
/// entry (A11).
struct ReadinessWidgetView: View {
    let entry: ReadinessEntry

    @Environment(\.widgetFamily) private var family

    /// Opens the app on tap (A7). The `garminsync` scheme is registered in
    /// the app's Info.plist; no deep-link route is handled (no deep-linking).
    private static let appURL = URL(string: "garminsync://open")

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

    var body: some View {
        Group {
            if let readiness = entry.readiness {
                scoreContent(readiness)
            } else {
                placeholderContent
            }
        }
        .padding(FieldLayout.screenInset)
        .containerBackground(for: .widget) {
            LinearGradient(
                colors: [WidgetPalette.faceTop, WidgetPalette.faceBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        .widgetURL(Self.appURL)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Self.accessibilityLabel(for: entry))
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

    /// Combined accessibility label in the same format as `ReadinessRingView`
    /// (R2.5); the placeholder title and hint when there is no computable
    /// readiness.
    static func accessibilityLabel(for entry: ReadinessEntry) -> String {
        guard let readiness = entry.readiness else {
            return "\(placeholderTitle(for: entry)) \(placeholderHint(for: entry))"
        }
        return String(
            format: NSLocalizedString(
                "Training readiness %d of 100, %@",
                comment: "Readiness ring accessibility label"
            ),
            readiness.score,
            bandLabel(readiness.band)
        )
    }

    /// Placeholder title: setup guidance when no watch is set up, otherwise a
    /// neutral heading while data collects.
    static func placeholderTitle(for entry: ReadinessEntry) -> String {
        switch entry.placeholder {
        case .setupRequired:
            return String(localized: "Set up in the app")
        case .collecting:
            return String(localized: "No readiness yet")
        }
    }

    /// Placeholder hint: where the user goes next for each placeholder state.
    static func placeholderHint(for entry: ReadinessEntry) -> String {
        switch entry.placeholder {
        case .setupRequired:
            return String(localized: "Connect your watch to see your readiness")
        case .collecting:
            return String(localized: "Sync your watch for readiness")
        }
    }

    /// systemSmall (D3): the score as a large mono number in the band color
    /// with the band label below it.
    @ViewBuilder
    private func scoreContent(_ readiness: ReadinessScore) -> some View {
        if family == .systemMedium {
            mediumContent(readiness)
        } else {
            smallContent(readiness)
        }
    }

    private func smallContent(_ readiness: ReadinessScore) -> some View {
        VStack(spacing: FieldLayout.spacing4) {
            Text(String(localized: "Readiness"))
                .font(FieldType.label)
                .foregroundStyle(WidgetPalette.labelSecondary)
            Text("\(readiness.score)")
                .font(FieldType.hero)
                .minimumScaleFactor(0.5)
                .foregroundStyle(Self.bandColor(readiness.band))
            Text(Self.bandLabel(readiness.band))
                .font(FieldType.label)
                .foregroundStyle(Self.bandColor(readiness.band))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// systemMedium (D3): the score with its band label, plus the five
    /// component sub-score rows with the app's labels (R1.3, R2.4). The score
    /// steps down to the numeric style so the five rows fit the family.
    private func mediumContent(_ readiness: ReadinessScore) -> some View {
        VStack(alignment: .leading, spacing: FieldLayout.spacing8) {
            HStack(alignment: .firstTextBaseline, spacing: FieldLayout.spacing8) {
                Text("\(readiness.score)")
                    .font(FieldType.numeric)
                    .minimumScaleFactor(0.5)
                    .foregroundStyle(Self.bandColor(readiness.band))
                Text(Self.bandLabel(readiness.band))
                    .font(FieldType.label)
                    .foregroundStyle(Self.bandColor(readiness.band))
            }
            componentRow(label: String(localized: "HRV"), value: readiness.hrvSubScore)
            componentRow(label: String(localized: "Resting HR"), value: readiness.rhrSubScore)
            componentRow(label: String(localized: "Sleep"), value: readiness.sleepSubScore)
            componentRow(label: String(localized: "Load"), value: readiness.loadSubScore)
            componentRow(label: String(localized: "Recovery"), value: readiness.recoverySubScore)
        }
    }

    /// One component sub-score row: the app's component label and the
    /// sub-score of 100.
    private func componentRow(label: String, value: Int) -> some View {
        HStack {
            Text(label)
                .font(FieldType.label)
                .foregroundStyle(WidgetPalette.labelSecondary)
            Spacer(minLength: FieldLayout.spacing8)
            Text("\(value)")
                .font(FieldType.label)
                .foregroundStyle(WidgetPalette.labelPrimary)
        }
    }

    /// Placeholder when the shared store has no computable readiness (D3,
    /// A11): never a "0" score and never a crash (R1.2). Shows setup guidance
    /// when no watch is set up, otherwise a sync hint.
    private var placeholderContent: some View {
        VStack(spacing: FieldLayout.spacing4) {
            Text(Self.placeholderTitle(for: entry))
                .font(FieldType.label)
                .foregroundStyle(WidgetPalette.labelPrimary)
            Text(Self.placeholderHint(for: entry))
                .font(FieldType.caption)
                .foregroundStyle(WidgetPalette.labelSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
