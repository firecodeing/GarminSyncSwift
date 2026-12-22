import Foundation
import SwiftUI

/// Heart Rate detail page: the last-24h heart-rate line chart with
/// tap/scrub inspection, or a "No synced data yet" placeholder when empty.
/// The header carries the sample date as its subtitle (D9).
struct HeartRateDetailView: View {
    let heartRateHistory: [HeartRatePoint]
    let sampleDate: Date?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                header
                CardSurface {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Heart Rate (last 24 h)")
                            .font(.headline)
                            .foregroundStyle(Color(.systemRed))
                        InspectableLineChart(points: heartRateHistory)
                    }
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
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

    private func formatShortDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, HH:mm"
        return formatter.string(from: date)
    }
}
