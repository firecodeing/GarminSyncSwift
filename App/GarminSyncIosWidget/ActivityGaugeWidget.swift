import Domain
import Presentation
import SwiftUI
import WidgetKit

/// Home-screen widget kind (the user request "add a new small widget with
/// the double guage"): a small square rendering the app's double activity
/// goal gauge — active energy on the outer arc, steps on the inner arc —
/// beneath which a two-item legend reads both values against their goals.
/// Shares the readiness widget's timeline provider and view model; pure
/// layout, every text and color decision lives in
/// `ReadinessWidgetViewModel`.
struct ActivityGaugeWidgetView: View {
    let entry: ReadinessEntry

    /// Shared widget palette, owned by the view model.
    private typealias Palette = ReadinessWidgetViewModel.WidgetPalette

    /// Gauge accents, owned by the view model.
    private typealias ActivityPalette = ReadinessWidgetViewModel.ActivityPalette

    /// `GoalGaugeView` draws at the documented 118 pt `VitalLayout.gaugeSize`;
    /// the small face scales it down so the square fits the gauge plus the
    /// two legend rows inside the widget's content area. The gauge renders
    /// in rings-only mode (`showsLegend: false`) — a side legend cannot fit
    /// the small face at a readable text size — and without the appear
    /// animation, because WidgetKit snapshot rendering may not run
    /// `onAppear` reliably.
    private static let gaugeScale: CGFloat = 0.68

    private var viewModel: ReadinessWidgetViewModel {
        ReadinessWidgetViewModel(entry: entry)
    }

    var body: some View {
        Group {
            switch viewModel.activityGaugeDisplayState {
            case .activityGauge(let activeEnergy, let steps, let activeEnergyLegend, let stepsLegend):
                gaugeContent(
                    activeEnergy: activeEnergy,
                    steps: steps,
                    activeEnergyLegend: activeEnergyLegend,
                    stepsLegend: stepsLegend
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
        .accessibilityElement(children: .combine)
        .accessibilityLabel(viewModel.activityGaugeAccessibilityLabel)
        .widgetURL(URL(string: "garminsync://open"))
    }

    /// The scaled double gauge with the two legend rows beneath, centered
    /// on the small square face. Nil values render empty tracks and em-dash
    /// legends — never fabricated numbers.
    private func gaugeContent(
        activeEnergy: Int?,
        steps: Int?,
        activeEnergyLegend: String,
        stepsLegend: String
    ) -> some View {
        VStack(spacing: 6) {
            GoalGaugeView(
                activeEnergy: activeEnergy,
                activeEnergyGoal: entry.goals?.activeEnergyGoal ?? ActivityGoals.activeEnergyCalories,
                steps: steps,
                stepsGoal: entry.goals?.stepsGoal ?? ActivityGoals.steps,
                showsLegend: false,
                animatesAppear: false
            )
            .scaleEffect(Self.gaugeScale)
            .frame(
                width: VitalLayout.gaugeSize * Self.gaugeScale,
                height: VitalLayout.gaugeSize * Self.gaugeScale
            )
            VStack(alignment: .leading, spacing: 4) {
                legendItem(dot: ActivityPalette.activeEnergy, text: activeEnergyLegend)
                legendItem(dot: ActivityPalette.steps, text: stepsLegend)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
    }

    /// One legend row: the gauge accent as a rounded-square dot with the
    /// value-vs-goal text owned by the view model.
    private func legendItem(dot: Color, text: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3)
                .fill(dot)
                .frame(width: 8, height: 8)
            Text(text)
                .font(VitalType.caption)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(ActivityPalette.legend)
        }
    }

    /// Placeholder when today has no activity data: never fabricated
    /// numbers — the same title and hint as the readiness widget's.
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

/// Home-screen widget kind rendering the double activity goal gauge in the
/// small family (D2.1): active energy on the outer arc, steps on the inner
/// arc. Served by the readiness widget's timeline provider — the same entry
/// recomputes both widget kinds.
struct ActivityGaugeWidget: Widget {
    let kind = "ActivityGaugeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ReadinessTimelineProvider()) { entry in
            ActivityGaugeWidgetView(entry: entry)
        }
        .configurationDisplayName(String(localized: "Activity Goals"))
        .description(String(localized: "Today's activity goal progress"))
        .supportedFamilies([.systemSmall])
    }
}

#Preview("Activity gauge — data", as: .systemSmall) {
    ActivityGaugeWidget()
} timeline: {
    ReadinessEntry(
        date: .now,
        readiness: nil,
        activity: DailyActivityTotal(date: .now, steps: 8432, calories: nil, activeCalories: 612)
    )
}

#Preview("Activity gauge — placeholder", as: .systemSmall) {
    ActivityGaugeWidget()
} timeline: {
    ReadinessEntry(date: .now, readiness: nil)
}
