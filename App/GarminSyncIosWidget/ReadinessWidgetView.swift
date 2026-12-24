import Domain
import Presentation
import SwiftUI
import WidgetKit

/// Home-screen stat for the Training Readiness Score in the Field Instrument
/// design system (R2): the score in the band color with the band label
/// (systemSmall), plus the five component sub-score rows (systemMedium, D3).
///
/// The band → color mapping duplicates `ReadinessRingView`'s private switch
/// (A6) and is pinned by widget unit tests (R2.1); layout metrics come from
/// `FieldLayout` and typography from `FieldType` (R2.3). Tapping opens the
/// app via `widgetURL` (A7); every failure state renders the placeholder
/// entry (A11).
struct ReadinessWidgetView: View {
    let entry: ReadinessEntry

    @Environment(\.widgetFamily) private var family

    /// Opens the app on tap (A7). The `garminsync` scheme is registered in
    /// the app's Info.plist; no deep-link route is handled (no deep-linking).
    private static let appURL = URL(string: "garminsync://open")

    var body: some View {
        ZStack {
            FieldPalette.surface
            Group {
                if let readiness = entry.readiness {
                    scoreContent(readiness)
                } else {
                    placeholderContent
                }
            }
        }
        .padding(FieldLayout.screenInset)
        .widgetURL(Self.appURL)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Self.accessibilityLabel(for: entry))
    }

    /// The band → color mapping, identical to `ReadinessRingView`'s private
    /// switch (A6); pinned by widget unit tests (R2.1).
    static func bandColor(_ band: ReadinessBand) -> Color {
        switch band {
        case .ready:
            return FieldPalette.green
        case .moderate:
            return FieldPalette.amber
        case .recover:
            return FieldPalette.red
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
    /// (R2.5); the placeholder text when there is no computable readiness.
    static func accessibilityLabel(for entry: ReadinessEntry) -> String {
        guard let readiness = entry.readiness else {
            return String(localized: "Sync your watch for readiness")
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
            Text("\(readiness.score)")
                .font(FieldType.hero)
                .minimumScaleFactor(0.5)
                .foregroundStyle(Self.bandColor(readiness.band))
            Text(Self.bandLabel(readiness.band))
                .font(FieldType.label)
                .foregroundStyle(Self.bandColor(readiness.band))
        }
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
                .foregroundStyle(FieldPalette.labelSecondary)
            Spacer(minLength: FieldLayout.spacing8)
            Text("\(value)")
                .font(FieldType.label)
                .foregroundStyle(FieldPalette.labelPrimary)
        }
    }

    /// Placeholder when the shared store has no computable readiness (D3,
    /// A11): never a "0" score and never a crash (R1.2).
    private var placeholderContent: some View {
        Text(String(localized: "Sync your watch for readiness"))
            .font(FieldType.caption)
            .foregroundStyle(FieldPalette.labelSecondary)
            .multilineTextAlignment(.center)
    }
}
