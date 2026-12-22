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
                        Text(String(localized: "Heart Rate (last 24 h)"))
                            .font(.headline)
                        InspectableLineChart(
                            points: heartRateHistory.map { ($0.timestamp, Double($0.heartRate)) },
                            tint: Color(.systemRed),
                            unit: String(localized: "bpm"),
                            axisLabel: String(localized: "Heart Rate"),
                            accessibilityLabel: String(
                                format: NSLocalizedString(
                                    "Heart rate line chart for the last 24 hours with %d samples",
                                    comment: "Heart rate chart accessibility label"
                                ),
                                heartRateHistory.count
                            )
                        )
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
