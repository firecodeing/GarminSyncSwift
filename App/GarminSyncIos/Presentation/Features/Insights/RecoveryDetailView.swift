import SwiftUI

/// Recovery Gap detail page: nocturnal HRV nightly medians for the last 30
/// nights with tap/scrub inspection, plus the suppression status.
struct RecoveryDetailView: View {
    let series: [HrvValue]
    let result: RecoveryGapResult

    var body: some View {
        ScrollView {
            CardSurface {
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(localized: "Nocturnal HRV, last 30 nights"))
                        .font(.headline)
                    InspectableLineChart(
                        points: series.map { ($0.timestamp, $0.value) },
                        tint: Color(.systemTeal),
                        unit: String(localized: "ms"),
                        axisLabel: String(localized: "HRV"),
                        accessibilityLabel: String(
                            format: NSLocalizedString(
                                "Nocturnal HRV line chart over the last 30 nights with %d nights",
                                comment: "Nocturnal HRV chart accessibility label"
                            ),
                            series.count
                        )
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
