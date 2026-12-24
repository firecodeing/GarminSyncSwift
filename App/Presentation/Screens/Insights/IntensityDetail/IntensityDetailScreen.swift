import Domain
import SwiftUI

/// Intensity Distribution detail page for the Field Instrument redesign:
/// the weekly vigorous share as a hero metric, the bare moderate and
/// vigorous bar charts for the trailing 7 days with tap/scrub inspection,
/// and the weekly totals as metric rows.
struct IntensityDetailScreen: View {
    let series: [DailyIntensity]
    let result: IntensityResult

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FieldLayout.sectionGap) {
                HeroMetric(
                    label: String(localized: "Vigorous share"),
                    value: "\(Int(result.vigorousPercent))",
                    unit: String(localized: "%"),
                    caption: String(localized: "of weekly minutes")
                )
                chartSection(
                    title: String(localized: "Moderate minutes"),
                    tint: FieldPalette.garminBlue,
                    points: series.map {
                        InspectableBarChart.BarPoint(day: $0.day, value: $0.moderateMinutes)
                    }
                )
                chartSection(
                    title: String(localized: "Vigorous minutes"),
                    tint: FieldPalette.orange,
                    points: series.map {
                        InspectableBarChart.BarPoint(day: $0.day, value: $0.vigorousMinutes)
                    }
                )
                VStack(spacing: 0) {
                    MetricRow(
                        title: String(localized: "Moderate total"),
                        value: minutesValue(result.totalModerateMinutes),
                        showsDivider: true
                    )
                    MetricRow(
                        title: String(localized: "Vigorous total"),
                        value: minutesValue(result.totalVigorousMinutes)
                    )
                }
            }
            .padding(FieldLayout.screenInset)
        }
        .fieldPageBackground()
        .navigationTitle(String(localized: "Intensity Distribution"))
    }

    /// Bare bar chart section: a section header over the chart, with no card
    /// surface around either.
    private func chartSection(
        title: String,
        tint: Color,
        points: [InspectableBarChart.BarPoint]
    ) -> some View {
        VStack(alignment: .leading, spacing: FieldLayout.spacing8) {
            Text(title)
                .font(FieldType.title)
                .foregroundStyle(FieldPalette.labelPrimary)
            InspectableBarChart(
                title: title,
                unit: String(localized: "min"),
                tint: tint,
                points: points
            )
        }
    }

    /// Minutes value for a weekly total.
    private func minutesValue(_ minutes: Double) -> String {
        String(
            format: NSLocalizedString("%d min", comment: "Intensity minutes"),
            Int(minutes)
        )
    }
}
