import SwiftUI

/// Heart Rate detail page: the last-24h heart-rate line chart with
/// tap/scrub inspection, or a "No synced data yet" placeholder when empty.
struct HeartRateDetailView: View {
    let heartRateHistory: [HeartRatePoint]

    var body: some View {
        ScrollView {
            CardSurface {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Heart Rate (last 24 h)")
                        .font(.headline)
                        .foregroundStyle(Color(.systemRed))
                    InspectableLineChart(points: heartRateHistory)
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Heart Rate")
    }
}
