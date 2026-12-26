import Presentation
import SwiftUI
import WidgetKit

/// Home-screen stat for the Training Readiness Score (R2): the small family
/// keeps the readiness score layout (D3); the medium family's readiness
/// score is replaced by the app's double activity goal gauge (D2), with
/// active energy on the outer arc and steps on the inner arc (D1). Pure
/// layout: every text, color, and label decision lives in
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

    /// Medium gauge accents, owned by the view model.
    private typealias ActivityPalette = ReadinessWidgetViewModel.ActivityPalette

    private var viewModel: ReadinessWidgetViewModel {
        ReadinessWidgetViewModel(entry: entry)
    }

    var body: some View {
        Group {
            if family == .systemMedium {
                mediumBody
            } else {
                smallBody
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
        .accessibilityLabel(
            family == .systemMedium ? viewModel.mediumAccessibilityLabel : viewModel.accessibilityLabel
        )
    }

    /// systemSmall (D3): the readiness score with its band label.
    @ViewBuilder
    private var smallBody: some View {
        switch viewModel.displayState {
        case .score(let scoreText, let bandColor, let bandLabel, _):
            smallContent(scoreText: scoreText, bandColor: bandColor, bandLabel: bandLabel)
        case .placeholder(let title, let hint):
            placeholderContent(title: title, hint: hint)
        }
    }

    /// systemMedium (D2): the double goal gauge replaces the readiness
    /// score; the placeholder still directs the user without readiness.
    @ViewBuilder
    private var mediumBody: some View {
        switch viewModel.mediumDisplayState {
        case .activityGauge(let activeEnergy, let steps, let activeEnergyLegend, let stepsLegend):
            mediumContent(
                activeEnergy: activeEnergy,
                steps: steps,
                activeEnergyLegend: activeEnergyLegend,
                stepsLegend: stepsLegend
            )
        case .placeholder(let title, let hint):
            placeholderContent(title: title, hint: hint)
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

    /// systemMedium (D2): the app's `GoalGaugeView` with active energy on
    /// the outer arc and steps on the inner arc (D1), plus the legend column.
    /// Rendered in the dark color scheme so the app palette's dark variants
    /// match the instrument face. Nil values render empty tracks and em-dash
    /// legends — never fabricated numbers.
    private func mediumContent(
        activeEnergy: Int?,
        steps: Int?,
        activeEnergyLegend: String,
        stepsLegend: String
    ) -> some View {
        HStack(spacing: 14) {
            GoalGaugeView(
                activeEnergy: activeEnergy,
                activeEnergyGoal: entry.goals?.activeEnergyGoal ?? ActivityGoals.activeEnergyCalories,
                steps: steps,
                stepsGoal: entry.goals?.stepsGoal ?? ActivityGoals.steps
            )
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 8) {
                legendItem(dot: ActivityPalette.activeEnergy, text: activeEnergyLegend)
                legendItem(dot: ActivityPalette.steps, text: stepsLegend)
            }
        }
        .environment(\.colorScheme, .dark)
    }

    /// One legend item: the gauge accent as a rounded-square dot with the
    /// value-vs-goal text owned by the view model, in the 12 pt caption
    /// style.
    private func legendItem(dot: Color, text: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3)
                .fill(dot)
                .frame(width: 9, height: 9)
            Text(text)
                .font(VitalType.caption)
                .monospacedDigit()
                .foregroundStyle(ActivityPalette.legend)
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
