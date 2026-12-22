import Foundation
import SwiftUI

/// Heart Rate detail page: a D/W/M/Y range switcher under the header, the
/// restyled line chart loaded per range through the injected loader, and
/// tap/scrub inspection. The header carries the sample date as its subtitle
/// (D9). The chart shows a "No synced data for this period" placeholder when
/// the selected range has no persisted data.
struct HeartRateDetailView: View {
    let sampleDate: Date?
    let loadSeries: GraphSeriesLoader

    @State private var selectedRange: GraphRange = .day
    @State private var series: GraphSeriesSnapshot?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                header
                ChartRangeSwitcher(selection: $selectedRange)
                CardSurface {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Heart Rate · \(selectedRange.title)")
                            .font(.headline)
                        InspectableLineChart(
                            points: chartPoints,
                            unit: "bpm",
                            tint: Color(.systemRed)
                        )
                    }
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .task(id: selectedRange) {
            series = await loadSeries(.heartRate, selectedRange, Date())
        }
    }

    /// Custom large-title header with the sample-date subtitle (D9).
    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Heart Rate")
                .font(.largeTitle.bold())
            if let sampleDate {
                Text("Sampled \(formatShortDate(sampleDate))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var chartPoints: [InspectableLineChart.LinePoint] {
        (series?.points ?? []).map {
            InspectableLineChart.LinePoint(timestamp: $0.date, value: $0.value)
        }
    }

    private func formatShortDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, HH:mm"
        return formatter.string(from: date)
    }
}
