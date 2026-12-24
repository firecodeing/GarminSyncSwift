import Domain
import SwiftUI

/// Deep Sleep Debt detail page for the Field Instrument redesign: the
/// 7-night deficit as a hero metric, the bare deep-minutes bar chart for the
/// last 30 nights with tap/scrub inspection, and the 7-night average against
/// the baseline as metric rows.
struct DeepSleepDetailScreen: View {
    let series: [ChartPoint]
    let result: DeepSleepDebtResult

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FieldLayout.sectionGap) {
                HeroMetric(
                    label: String(localized: "Deep sleep deficit"),
                    value: "\(Int(result.deficitMinutes))",
                    unit: String(localized: "min"),
                    caption: String(localized: "7-night average vs baseline")
                )
                chartSection
                VStack(spacing: 0) {
                    MetricRow(
                        title: String(localized: "7-night average"),
                        value: minutesValue(result.averageDeepMinutes),
                        showsDivider: true
                    )
                    MetricRow(
                        title: String(localized: "Baseline"),
                        value: minutesValue(result.baselineDeepMinutes)
                    )
                }
            }
            .padding(FieldLayout.screenInset)
        }
        .fieldPageBackground()
        .navigationTitle(String(localized: "Deep Sleep Debt"))
    }

    /// Bare bar chart section: a section header over the chart, with no card
    /// surface around either.
    private var chartSection: some View {
        VStack(alignment: .leading, spacing: FieldLayout.spacing8) {
            Text(String(localized: "Deep sleep minutes"))
                .font(FieldType.title)
                .foregroundStyle(FieldPalette.labelPrimary)
            InspectableBarChart(
                title: String(localized: "Deep sleep minutes"),
                unit: String(localized: "min"),
                tint: FieldPalette.indigo,
                points: series.map { InspectableBarChart.BarPoint(day: $0.date, value: $0.value) }
            )
        }
    }

    /// Minutes value for a deep-sleep figure.
    private func minutesValue(_ minutes: Double) -> String {
        String(
            format: NSLocalizedString("%d min", comment: "Deep sleep minutes"),
            Int(minutes)
        )
    }
}
