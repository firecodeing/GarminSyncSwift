import SwiftUI

/// Training Load detail page: daily workload for the trailing 28 days with
/// tap/scrub inspection, the ACWR band, and the caveat that ACWR is
/// scientifically contested and is not an injury predictor.
struct TrainingLoadDetailScreen: View {
    let series: [ChartPoint]
    let result: TrainingLoadResult

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                CardSurface {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(String(localized: "Daily workload, last 28 days"))
                            .font(.headline)
                        InspectableBarChart(
                            title: String(localized: "Daily workload"),
                            unit: String(localized: "min"),
                            tint: Color(.systemOrange),
                            points: series.map { InspectableBarChart.BarPoint(day: $0.date, value: $0.value) }
                        )
                        Text(
                            String(
                                format: NSLocalizedString(
                                    "ACWR %.2f — %@",
                                    comment: "ACWR value and band"
                                ),
                                result.acwr,
                                AcwrBandMapper.label(for: result.band)
                            )
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
                CardSurface {
                    Text(
                        String(localized: "ACWR is scientifically contested and is not an injury predictor.")
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(String(localized: "Training Load"))
    }
}
