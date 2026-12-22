import SwiftUI

/// HRV detail page: last-night and weekly averages with a status label
/// against the persisted baseline range (summary card unchanged), plus the
/// restyled trend line chart loaded per D/W/M/Y range by the screen view
/// model. The chart shades the persisted baseline balanced range as a
/// reference band behind the line. Shows a placeholder when no data is
/// synced.
struct HrvDetailScreen: View {
    @ObservedObject var viewModel: HrvDetailScreenViewModel

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                ChartRangeSwitcher(selection: $viewModel.selectedRange)
                if let summary = viewModel.hrvSummary, summary.lastNightAverage != nil {
                    summaryCard(summary: summary)
                    chartCard
                } else {
                    placeholderCard
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("HRV")
        .task(id: viewModel.selectedRange) {
            await viewModel.load()
        }
    }

    private func summaryCard(summary: MyDayStatsSnapshot.HrvSummary) -> some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    if let lastNight = summary.lastNightAverage {
                        Text("Last night \(NumberFormatters.decimal0(lastNight)) ms")
                            .font(.title3.bold())
                    }
                    if let weekly = summary.weeklyAverage {
                        Text("· Weekly avg \(NumberFormatters.decimal0(weekly)) ms")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Text("Status: \(HrvStatusMapper.detailedStatus(summary: summary))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let lower = summary.baselineBalancedLower, let upper = summary.baselineBalancedUpper {
                    Text("Baseline \(NumberFormatters.decimal0(lower))–\(NumberFormatters.decimal0(upper)) ms")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var chartCard: some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                Text("Trend · \(viewModel.selectedRange.title)")
                    .font(.headline)
                InspectableLineChart(
                    points: viewModel.chartPoints,
                    unit: "ms",
                    tint: Color(.systemPink),
                    referenceBand: viewModel.referenceBand
                )
            }
        }
    }

    private var placeholderCard: some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                Text("HRV")
                    .font(.headline)
                Text("No synced data yet")
                    .foregroundStyle(.secondary)
            }
        }
    }
}
