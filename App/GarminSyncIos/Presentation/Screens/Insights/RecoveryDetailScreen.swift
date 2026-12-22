import SwiftUI

/// Recovery Gap detail page: nocturnal HRV nightly medians for the last 30
/// nights with tap/scrub inspection, plus the suppression status.
struct RecoveryDetailScreen: View {
    let series: [ChartPoint]
    let result: RecoveryGapResult

    var body: some View {
        ScrollView {
            CardSurface {
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(localized: "Nocturnal HRV, last 30 nights"))
                        .font(.headline)
                    InspectableLineChart(
                        points: series.map {
                            InspectableLineChart.LinePoint(timestamp: $0.date, value: $0.value)
                        },
                        unit: String(localized: "ms"),
                        tint: Color(.systemTeal)
                    )
                    Text(
                        String(
                            format: NSLocalizedString(
                                "%d suppressed nights in the last 7 days; baseline %d ms",
                                comment: "Recovery gap summary"
                            ),
                            result.suppressedNights,
                            Int(result.baselineHrv)
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(String(localized: "Recovery Gap"))
    }
}
