import SwiftUI

/// Training Load detail page: daily workload for the trailing 28 days with
/// tap/scrub inspection, the ACWR band, and the caveat that ACWR is
/// scientifically contested and is not an injury predictor.
struct TrainingLoadDetailView: View {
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
                                bandLabel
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

    private var bandLabel: String {
        switch result.band {
        case .high:
            return String(localized: "High")
        case .low:
            return String(localized: "Low")
        case .sustainable:
            return String(localized: "Sustainable")
        case .intermediate:
            return String(localized: "Intermediate")
        }
    }
}
