import Domain
import SwiftUI

/// HRV detail page for the Field Instrument redesign: a last-night hero
/// metric with a status pill, a metrics grid with the weekly average and
/// the persisted baseline range, and the bare trend line chart loaded per
/// D/W/M/Y range by the screen view model. The chart shades the persisted
/// baseline balanced range as a reference band behind the line. Shows bare
/// placeholder text when no data is synced.
struct HrvDetailScreen: View {
    @ObservedObject var viewModel: HrvDetailScreenViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FieldLayout.sectionGap) {
                ChartRangeSwitcher(selection: $viewModel.selectedRange)
                if let summary = viewModel.hrvSummary, summary.lastNightAverage != nil {
                    summarySection(summary: summary)
                    chartSection
                } else {
                    placeholderText
                }
            }
            .padding(FieldLayout.screenInset)
        }
        .fieldPageBackground()
        .navigationTitle("HRV")
        .task(id: viewModel.selectedRange) {
            await viewModel.load()
        }
    }

    /// Hero metric with the last-night average, the status pill, and a
    /// metrics grid with the weekly average and the baseline range.
    private func summarySection(summary: MyDayStatsSnapshot.HrvSummary) -> some View {
        let lastNight = summary.lastNightAverage ?? 0
        return VStack(alignment: .leading, spacing: FieldLayout.spacing12) {
            HeroMetric(
                label: String(localized: "Last Night"),
                value: NumberFormatters.decimal0(lastNight),
                unit: String(localized: "ms")
            )
            StatusPill(
                label: HrvStatusMapper.shortStatus(lastNight: lastNight, summary: summary),
                tint: statusTint(summary: summary)
            )
            MetricsGrid(cells: [
                MetricsGrid.MetricCell(
                    label: String(localized: "Weekly Average"),
                    value: summary.weeklyAverage.map {
                        "\(NumberFormatters.decimal0($0)) \(String(localized: "ms"))"
                    } ?? "—"
                ),
                MetricsGrid.MetricCell(
                    label: String(localized: "Baseline"),
                    value: baselineText(summary: summary)
                ),
            ])
        }
    }

    /// Bare trend line chart section: a section header over the chart, with
    /// no card surface around either.
    private var chartSection: some View {
        VStack(alignment: .leading, spacing: FieldLayout.spacing8) {
            Text("Trend")
                .font(FieldType.title)
                .foregroundStyle(FieldPalette.labelPrimary)
            InspectableLineChart(
                points: viewModel.chartPoints,
                unit: String(localized: "ms"),
                tint: FieldPalette.teal,
                referenceBand: viewModel.referenceBand
            )
        }
    }

    /// The persisted baseline balanced range, e.g. "50–70 ms", or "—" when
    /// no baseline exists.
    private func baselineText(summary: MyDayStatsSnapshot.HrvSummary) -> String {
        guard let lower = summary.baselineBalancedLower, let upper = summary.baselineBalancedUpper else {
            return "—"
        }
        return "\(NumberFormatters.decimal0(lower))–\(NumberFormatters.decimal0(upper)) \(String(localized: "ms"))"
    }

    /// Pill tint for the status: balanced is green, below baseline amber,
    /// above baseline red, and a missing baseline a neutral blue.
    private func statusTint(summary: MyDayStatsSnapshot.HrvSummary) -> StatusPill.Tint {
        guard
            let lastNight = summary.lastNightAverage,
            let lower = summary.baselineBalancedLower,
            let upper = summary.baselineBalancedUpper else
        {
            return .garminBlue
        }
        if lastNight < lower {
            return .amber
        }
        if lastNight > upper {
            return .red
        }
        return .green
    }

    private var placeholderText: some View {
        Text("No synced data yet")
            .font(FieldType.body)
            .foregroundStyle(FieldPalette.labelSecondary)
    }
}
