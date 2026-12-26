import SwiftUI

/// HRV detail per the Vital redesign (plan section 5.6): the day
/// navigation row, the hero card (the selected night's average with the
/// `HrvStatusMapper` badge, a `TrendLineChart` over the selected day's
/// anchored range with the persisted baseline band, and the takeaway vs
/// the baseline), the StatRow (Weekly average / Baseline low / Baseline
/// high, em dash per nil field), the 30-day trend card (multi-day mode
/// with visible axes, the baseline band, inspection and window paging —
/// AC-D12/AC-D13) and the hrv-accent insight card derived from the
/// position within the baseline band. The page mounts the HRV mesh
/// through `cardPageBackground` (AC-M1). Missing data renders em-dash
/// paths — never a fabricated value.
struct HrvDetailScreen: View {
    @ObservedObject var viewModel: HrvDetailScreenViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: VitalLayout.sectionGap) {
                DateNavRow(
                    date: viewModel.selectedDate,
                    canGoPrevious: viewModel.canGoPrevious,
                    canGoNext: viewModel.canGoNext,
                    onPrevious: { Task { await viewModel.shiftDay(by: -1) } },
                    onNext: { Task { await viewModel.shiftDay(by: 1) } }
                )
                heroCard
                trendCard
                if let message = viewModel.insightMessage {
                    InsightCard(
                        accent: VitalPalette.hrv,
                        leadIn: String(localized: "What this means:"),
                        message: message
                    )
                }
            }
            .padding(VitalLayout.pageInsets)
        }
        .cardPageBackground(.hrv)
        .navigationTitle(String(localized: "HRV"))
        .task {
            await viewModel.load()
        }
    }

    /// The hero card: the selected night's average with the status badge,
    /// the day-range trend chart with the persisted baseline band, and
    /// the takeaway vs the baseline.
    private var heroCard: some View {
        MetricCard(
            label: viewModel.heroLabel,
            value: viewModel.heroValue,
            unit: String(localized: "ms"),
            badge: viewModel.hrvBadge,
            chart: {
                TrendLineChart(
                    title: String(localized: "HRV"),
                    unit: String(localized: "ms"),
                    accent: VitalPalette.hrv,
                    points: viewModel.dayPoints,
                    referenceBand: viewModel.baselineBand,
                    onNavigate: { direction in
                        Task { await viewModel.shiftDay(by: direction == .next ? 1 : -1) }
                    }
                )
            },
            takeaway: viewModel.heroTakeaway,
            statRow: StatRow(
                .init(
                    label: String(localized: "Weekly average"),
                    value: viewModel.weeklyAverageValue,
                    unit: String(localized: "ms")
                ),
                .init(
                    label: String(localized: "Baseline low"),
                    value: viewModel.baselineLowValue,
                    unit: String(localized: "ms")
                ),
                .init(
                    label: String(localized: "Baseline high"),
                    value: viewModel.baselineHighValue,
                    unit: String(localized: "ms")
                )
            )
        )
    }

    /// The 30-day trend card: multi-day mode with visible axes, the
    /// baseline band, the dashed average rule, touch inspection and
    /// window paging (AC-D12/AC-D13). The value line shows the current
    /// window.
    private var trendCard: some View {
        MetricCard(
            label: String(localized: "HRV trend"),
            value: viewModel.trendWindowLabel,
            chart: {
                TrendLineChart(
                    title: String(localized: "HRV trend"),
                    unit: String(localized: "ms"),
                    accent: VitalPalette.hrv,
                    points: viewModel.trendPoints,
                    referenceBand: viewModel.trendBaselineBand,
                    showsAverageRule: true,
                    showsAxes: true,
                    onNavigate: { direction in
                        Task { await viewModel.pageTrend(direction: direction) }
                    }
                )
            },
            // The visible y axis reserves a leading label column inside
            // the chart frame; the card's text lines up with the plot.
            contentLeadingInset: TrendLineChart.yAxisInset
        )
    }
}
