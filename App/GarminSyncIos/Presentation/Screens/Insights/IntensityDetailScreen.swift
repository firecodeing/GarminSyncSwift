import SwiftUI

/// Intensity Distribution detail page: daily moderate and vigorous minutes
/// for the trailing 7 days with tap/scrub inspection, plus the weekly
/// vigorous share.
struct IntensityDetailScreen: View {
    let series: [DailyIntensity]
    let result: IntensityResult

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                CardSurface {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(String(localized: "Moderate minutes, last 7 days"))
                            .font(.headline)
                        InspectableBarChart(
                            title: String(localized: "Moderate minutes"),
                            unit: String(localized: "min"),
                            tint: Color(.systemBlue),
                            points: series.map { InspectableBarChart.BarPoint(day: $0.day, value: $0.moderateMinutes) }
                        )
                    }
                }
                CardSurface {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(String(localized: "Vigorous minutes, last 7 days"))
                            .font(.headline)
                        InspectableBarChart(
                            title: String(localized: "Vigorous minutes"),
                            unit: String(localized: "min"),
                            tint: Color(.systemOrange),
                            points: series.map { InspectableBarChart.BarPoint(day: $0.day, value: $0.vigorousMinutes) }
                        )
                    }
                }
                CardSurface {
                    Text(
                        String(
                            format: NSLocalizedString(
                                "%d%% vigorous of weekly minutes",
                                comment: "Intensity distribution summary"
                            ),
                            Int(result.vigorousPercent)
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(String(localized: "Intensity Distribution"))
    }
}
