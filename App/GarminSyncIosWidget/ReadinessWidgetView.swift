import Presentation
import SwiftUI
import WidgetKit

/// Home-screen stat for the Training Readiness Score (R2). Pure layout:
/// every text, color, and label decision lives in
/// `ReadinessWidgetViewModel`, which maps the timeline entry to a display
/// state this view renders.
///
/// The widget renders as a dark instrument face with bright band colors
/// instead of a page-colored surface, which reads as a blank card on the
/// home screen. Typography uses the Vital system font styles. Tapping opens
/// the app via `widgetURL` (A7); every failure state renders the placeholder
/// entry (A11).
struct ReadinessWidgetView: View {
    let entry: ReadinessEntry

    @Environment(\.widgetFamily) private var family

    /// Opens the app on tap (A7). The `garminsync` scheme is registered in
    /// the app's Info.plist; no deep-link route is handled (no deep-linking).
    private static let appURL = URL(string: "garminsync://open")

    /// Shared widget palette, owned by the view model.
    private typealias Palette = ReadinessWidgetViewModel.WidgetPalette

    private var viewModel: ReadinessWidgetViewModel {
        ReadinessWidgetViewModel(entry: entry)
    }

    var body: some View {
        Group {
            switch viewModel.displayState {
            case .score(let scoreText, let bandColor, let bandLabel, let components):
                scoreContent(
                    scoreText: scoreText,
                    bandColor: bandColor,
                    bandLabel: bandLabel,
                    components: components
                )
            case .placeholder(let title, let hint):
                placeholderContent(title: title, hint: hint)
            }
        }
        .padding(16)
        .containerBackground(for: .widget) {
            LinearGradient(
                colors: [Palette.faceTop, Palette.faceBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        .widgetURL(Self.appURL)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(viewModel.accessibilityLabel)
    }

    /// Chooses the small or medium layout (D3).
    @ViewBuilder
    private func scoreContent(
        scoreText: String,
        bandColor: Color,
        bandLabel: String,
        components: [(label: String, value: Int)]
    ) -> some View {
        if family == .systemMedium {
            mediumContent(
                scoreText: scoreText,
                bandColor: bandColor,
                bandLabel: bandLabel,
                components: components
            )
        } else {
            smallContent(scoreText: scoreText, bandColor: bandColor, bandLabel: bandLabel)
        }
    }

    private func smallContent(scoreText: String, bandColor: Color, bandLabel: String) -> some View {
        VStack(spacing: 4) {
            Text(String(localized: "Readiness"))
                .font(VitalType.unit)
                .foregroundStyle(Palette.labelSecondary)
            Text(scoreText)
                .font(VitalType.hero.monospacedDigit())
                .minimumScaleFactor(0.5)
                .foregroundStyle(bandColor)
            Text(bandLabel)
                .font(VitalType.unit)
                .foregroundStyle(bandColor)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// systemMedium (D3): the score with its band label, plus the component
    /// sub-score rows. The score steps down to the numeric style so the rows
    /// fit the family.
    private func mediumContent(
        scoreText: String,
        bandColor: Color,
        bandLabel: String,
        components: [(label: String, value: Int)]
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(scoreText)
                    .font(VitalType.tileValue.monospacedDigit())
                    .minimumScaleFactor(0.5)
                    .foregroundStyle(bandColor)
                Text(bandLabel)
                    .font(VitalType.unit)
                    .foregroundStyle(bandColor)
            }
            ForEach(components.indices, id: \.self) { index in
                componentRow(label: components[index].label, value: components[index].value)
            }
        }
    }

    /// One component sub-score row: the app's component label and the
    /// sub-score of 100.
    private func componentRow(label: String, value: Int) -> some View {
        HStack {
            Text(label)
                .font(VitalType.unit)
                .foregroundStyle(Palette.labelSecondary)
            Spacer(minLength: 8)
            Text("\(value)")
                .font(VitalType.unit)
                .foregroundStyle(Palette.labelPrimary)
        }
    }

    /// Placeholder when the shared store has no computable readiness (D3,
    /// A11): never a "0" score and never a crash (R1.2).
    private func placeholderContent(title: String, hint: String) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(VitalType.unit)
                .foregroundStyle(Palette.labelPrimary)
            Text(hint)
                .font(VitalType.caption)
                .foregroundStyle(Palette.labelSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
