import Charts
import SwiftUI

/// HRV detail page: last-night and weekly averages with a status label
/// against the persisted baseline range, plus a trend line chart of the
/// recent samples with the baseline bounds marked as reference rules.
/// Pure view over the snapshot slice; shows a placeholder when no data is
/// synced.
struct HrvDetailView: View {
    let stats: MyDayStatsSnapshot.HrvStats

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                if let summary = stats.summary, summary.lastNightAverage != nil {
                    summaryCard(summary: summary)
                    chartCard(title: "Trend") {
                        if stats.samples.isEmpty {
                            Text("No synced data yet")
                                .foregroundStyle(.secondary)
                        } else {
                            trendChart(summary: summary)
                        }
                    }
                } else {
                    placeholderCard
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("HRV")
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

    private func trendChart(summary: MyDayStatsSnapshot.HrvSummary) -> some View {
        Chart {
            ForEach(stats.samples, id: \.timestamp) { point in
                LineMark(
                    x: .value("Time", point.timestamp),
                    y: .value("HRV (ms)", point.value)
                )
                .foregroundStyle(Color(.systemPink))
            }
            if let lower = summary.baselineBalancedLower {
                RuleMark(y: .value("Baseline lower", lower))
                    .foregroundStyle(Color.secondary.opacity(0.5))
            }
            if let upper = summary.baselineBalancedUpper {
                RuleMark(y: .value("Baseline upper", upper))
                    .foregroundStyle(Color.secondary.opacity(0.5))
            }
        }
        .frame(height: 160)
        .accessibilityLabel("HRV trend over the recent samples with \(stats.samples.count) samples")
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

    private func chartCard<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.headline)
                content()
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
