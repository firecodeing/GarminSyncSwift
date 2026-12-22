import SwiftUI

/// HRV detail page: last-night and weekly averages with a status label
/// against the persisted baseline range (summary card unchanged), plus the
/// restyled trend line chart loaded per D/W/M/Y range through the injected
/// loader. The chart shades the persisted baseline balanced range as a
/// reference band behind the line. Pure view over the snapshot slice and the
/// loaded series; shows a placeholder when no data is synced.
struct HrvDetailView: View {
    let stats: MyDayStatsSnapshot.HrvStats
    let loadSeries: GraphSeriesLoader

    @State private var selectedRange: GraphRange = .day
    @State private var series: GraphSeriesSnapshot?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                ChartRangeSwitcher(selection: $selectedRange)
                if let summary = stats.summary, summary.lastNightAverage != nil {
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
        .task(id: selectedRange) {
            series = await loadSeries(.hrv, selectedRange, Date())
        }
    }

    private func summaryCard(summary: MyDayStatsSnapshot.HrvSummary) -> some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    if let lastNight = summary.lastNightAverage {
                        Text("Last night \(formatValue(lastNight)) ms")
                            .font(.title3.bold())
                    }
                    if let weekly = summary.weeklyAverage {
                        Text("· Weekly avg \(formatValue(weekly)) ms")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Text("Status: \(statusText(summary: summary))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let lower = summary.baselineBalancedLower, let upper = summary.baselineBalancedUpper {
                    Text("Baseline \(formatValue(lower))–\(formatValue(upper)) ms")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var chartCard: some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                Text("Trend · \(selectedRange.title)")
                    .font(.headline)
                InspectableLineChart(
                    points: chartPoints,
                    unit: "ms",
                    tint: Color(.systemPink),
                    referenceBand: referenceBand
                )
            }
        }
    }

    private var chartPoints: [InspectableLineChart.LinePoint] {
        (series?.points ?? []).map {
            InspectableLineChart.LinePoint(timestamp: $0.date, value: $0.value)
        }
    }

    /// The persisted baseline balanced range as the chart's reference band,
    /// from the loaded series' summary (falling back to the snapshot slice).
    private var referenceBand: (lower: Double, upper: Double)? {
        let summary = series?.hrvSummary ?? stats.summary
        guard let lower = summary?.baselineBalancedLower, let upper = summary?.baselineBalancedUpper else {
            return nil
        }
        return (lower: lower, upper: upper)
    }

    /// Status label against the persisted baseline range.
    private func statusText(summary: MyDayStatsSnapshot.HrvSummary) -> String {
        guard let lastNight = summary.lastNightAverage else { return String(localized: "unknown") }
        guard let lower = summary.baselineBalancedLower, let upper = summary.baselineBalancedUpper else {
            return String(localized: "no baseline")
        }
        if lastNight < lower {
            return String(localized: "low (below baseline)")
        }
        if lastNight > upper {
            return String(localized: "high (above baseline)")
        }
        return String(localized: "balanced (within baseline)")
    }

    private func formatValue(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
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
