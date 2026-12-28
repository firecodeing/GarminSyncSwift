import Domain
import SwiftUI

/// The sleep and activity insight card lists of the insights page (plan
/// section 5.8): each fired insight becomes a MetricCard with value,
/// badge, chart slot and takeaway — pushing its detail page where one
/// exists, value-only where none does. The card content strings come
/// from `InsightsCardContent` so the list and the detail pages never
/// drift apart.
@MainActor
struct InsightsCards: View {
    let snapshot: InsightsSnapshot
    let viewModel: InsightsScreenViewModel

    var body: some View {
        VStack(spacing: VitalLayout.sectionGap) {
            if viewModel.hasSleepInsights(for: snapshot) {
                sectionHeader(String(localized: "Sleep"))
                sleepCards
            }
            if viewModel.hasActivityInsights(for: snapshot) {
                sectionHeader(String(localized: "Activity"))
                activityCards
            } else if viewModel.shouldExplainMissingActivitySection(for: snapshot) {
                // No activity insight fired and the week records no positive
                // minutes: the section is absent for lack of input, so an
                // explanatory note takes its place instead of a silent gap.
                InsightCard(
                    accent: VitalPalette.ink3,
                    leadIn: String(localized: "Activity"),
                    message: String(localized: "Insights need daily activity minutes to compare your trends.")
                )
            }
        }
    }

    /// Sleep insight cards in display order (S1–S4).
    @ViewBuilder
    private var sleepCards: some View {
        VStack(spacing: VitalLayout.cardGap) {
            if let result = snapshot.deepSleepDebt {
                MetricCard(
                    label: String(localized: "Deep Sleep Debt"),
                    value: viewModel.deepSleepDebtValue(for: result),
                    badge: InsightsCardContent.deepSleepDebtBadge(for: result),
                    chart: {
                        MetricBarChart(
                            title: String(localized: "Deep sleep minutes"),
                            unit: String(localized: "min"),
                            accent: VitalPalette.sleepDeep,
                            points: snapshot.deepSleepNights
                        )
                    },
                    takeaway: InsightsCardContent.deepSleepDebtTakeaway(for: result),
                    showsMore: true,
                    destination: DeepSleepDetailScreen(series: snapshot.deepSleepNights, result: result)
                )
            }
            if let result = snapshot.sleepPerformance {
                MetricCard(
                    label: String(localized: "Sleep & Performance"),
                    value: viewModel.sleepPerformanceValue(for: result),
                    badge: InsightsCardContent.sleepPerformanceBadge(for: result),
                    chart: { EmptyView() },
                    takeaway: InsightsCardContent.sleepPerformanceTakeaway(for: result)
                )
            }
            if let result = snapshot.remTrend {
                MetricCard(
                    label: String(localized: "REM Trend"),
                    value: viewModel.remTrendValue(for: result),
                    badge: InsightsCardContent.remTrendBadge(for: result),
                    chart: {
                        MetricBarChart(
                            title: String(localized: "REM share"),
                            unit: String(localized: "%"),
                            accent: VitalPalette.sleepRem,
                            points: snapshot.remNights
                        )
                    },
                    takeaway: InsightsCardContent.remTrendTakeaway(for: result),
                    showsMore: true,
                    destination: RemTrendDetailScreen(series: snapshot.remNights, result: result)
                )
            }
            if let result = snapshot.sleepRegularity {
                MetricCard(
                    label: String(localized: "Sleep Regularity"),
                    value: viewModel.sleepRegularityValue(for: result),
                    badge: InsightsCardContent.sleepRegularityBadge(for: result),
                    chart: { EmptyView() },
                    takeaway: InsightsCardContent.sleepRegularityTakeaway(for: result)
                )
            }
        }
    }

    /// Activity insight cards in display order (A2–A5); the weekly
    /// structure card keeps its suggestions caption beneath it.
    @ViewBuilder
    private var activityCards: some View {
        VStack(spacing: VitalLayout.cardGap) {
            if let result = snapshot.intensityDistribution {
                MetricCard(
                    label: String(localized: "Intensity Distribution"),
                    value: viewModel.intensityValue(for: result),
                    badge: InsightsCardContent.intensityBadge(for: result),
                    chart: { IntensityCharts(days: snapshot.intensityDays) },
                    takeaway: InsightsCardContent.intensityTakeaway(for: result),
                    showsMore: true,
                    destination: IntensityDetailScreen(series: snapshot.intensityDays, result: result)
                )
            }
            if let result = snapshot.recoveryGap {
                MetricCard(
                    label: String(localized: "Recovery Gap"),
                    value: viewModel.recoveryGapValue(for: result),
                    badge: InsightsCardContent.recoveryGapBadge(for: result),
                    chart: {
                        MetricBarChart(
                            title: String(localized: "Nocturnal HRV"),
                            unit: String(localized: "ms"),
                            accent: VitalPalette.hrv,
                            points: snapshot.nocturnalHrv
                        )
                    },
                    takeaway: InsightsCardContent.recoveryGapTakeaway(for: result),
                    showsMore: true,
                    destination: RecoveryDetailScreen(series: snapshot.nocturnalHrv, result: result)
                )
            }
            if let result = snapshot.consistency {
                MetricCard(
                    label: String(localized: "Consistency vs Intensity"),
                    value: viewModel.consistencyValue(for: result),
                    badge: InsightsCardContent.consistencyBadge(for: result),
                    chart: { EmptyView() },
                    takeaway: InsightsCardContent.consistencyTakeaway(for: result)
                )
            }
            if let result = snapshot.weeklyStructure {
                MetricCard(
                    label: String(localized: "Weekly Structure"),
                    value: viewModel.weeklyStructureValue(for: result),
                    badge: InsightsCardContent.weeklyStructureBadge(for: result),
                    chart: { EmptyView() },
                    takeaway: InsightsCardContent.weeklyStructureTakeaway(for: result)
                )
                if !result.suggestions.isEmpty {
                    Text(viewModel.weeklySuggestionsText(for: result))
                        .font(VitalType.caption)
                        .foregroundStyle(VitalPalette.ink3)
                }
            }
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(VitalType.screenTitle)
            .foregroundStyle(VitalPalette.ink)
    }
}
