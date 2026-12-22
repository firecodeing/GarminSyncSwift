import SwiftUI

/// Deep Sleep Debt detail page: deep minutes for the last 30 nights with
/// tap/scrub inspection, plus the 7-night average against the baseline.
struct DeepSleepDetailScreen: View {
    let series: [ChartPoint]
    let result: DeepSleepDebtResult

    var body: some View {
        ScrollView {
            CardSurface {
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(localized: "Deep sleep minutes, last 30 nights"))
                        .font(.headline)
                    InspectableBarChart(
                        title: String(localized: "Deep sleep minutes"),
                        unit: String(localized: "min"),
                        tint: Color(.systemIndigo),
                        points: series.map { InspectableBarChart.BarPoint(day: $0.date, value: $0.value) }
                    )
                    Text(
                        String(
                            format: NSLocalizedString(
                                "7-night average %d min vs %d min baseline",
                                comment: "Deep sleep debt summary"
                            ),
                            Int(result.averageDeepMinutes),
                            Int(result.baselineDeepMinutes)
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(String(localized: "Deep Sleep Debt"))
    }
}
