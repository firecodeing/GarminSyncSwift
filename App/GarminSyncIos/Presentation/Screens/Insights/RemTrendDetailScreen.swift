import SwiftUI

/// REM Trend detail page: REM share for the last 30 nights with tap/scrub
/// inspection, plus last night against the baseline.
struct RemTrendDetailScreen: View {
    let series: [ChartPoint]
    let result: RemTrendResult

    var body: some View {
        ScrollView {
            CardSurface {
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(localized: "REM share, last 30 nights"))
                        .font(.headline)
                    InspectableBarChart(
                        title: String(localized: "REM share"),
                        unit: String(localized: "%"),
                        tint: Color(.systemPurple),
                        points: series.map { InspectableBarChart.BarPoint(day: $0.date, value: $0.value) }
                    )
                    Text(
                        String(
                            format: NSLocalizedString(
                                "Last night %d%% vs %d%% baseline",
                                comment: "REM trend summary"
                            ),
                            Int(result.lastRemPercent),
                            Int(result.baselineRemPercent)
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(String(localized: "REM Trend"))
    }
}
