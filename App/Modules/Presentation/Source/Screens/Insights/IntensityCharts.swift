import Domain
import SwiftUI

/// The moderate and vigorous minute bar charts of the intensity series,
/// shared by the intensity list card and the intensity detail page so
/// both render the same two charts from the same days.
struct IntensityCharts: View {
    let days: [DailyIntensity]

    var body: some View {
        VStack(spacing: VitalLayout.cardGap) {
            MetricBarChart(
                title: String(localized: "Moderate minutes"),
                unit: String(localized: "min"),
                accent: VitalPalette.stressBand1,
                points: days.map {
                    ChartPoint(date: $0.day, value: $0.moderateMinutes)
                }
            )
            MetricBarChart(
                title: String(localized: "Vigorous minutes"),
                unit: String(localized: "min"),
                accent: VitalPalette.stress,
                points: days.map {
                    ChartPoint(date: $0.day, value: $0.vigorousMinutes)
                }
            )
        }
    }
}
