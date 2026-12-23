import Domain
import SwiftUI

/// REM Trend detail page for the Field Instrument redesign: last night's
/// REM share as a hero metric, the bare REM-share bar chart for the last 30
/// nights with tap/scrub inspection, and the baseline and drop as metric
/// rows.
struct RemTrendDetailScreen: View {
    let series: [ChartPoint]
    let result: RemTrendResult

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FieldLayout.sectionGap) {
                HeroMetric(
                    label: String(localized: "REM share"),
                    value: "\(Int(result.lastRemPercent))",
                    unit: String(localized: "%"),
                    caption: String(localized: "last night")
                )
                chartSection
                VStack(spacing: 0) {
                    MetricRow(
                        title: String(localized: "30-night baseline"),
                        value: percentValue(result.baselineRemPercent),
                        showsDivider: true
                    )
                    MetricRow(
                        title: String(localized: "Drop vs baseline"),
                        value: String(
                            format: NSLocalizedString("%d pts", comment: "Percentage points"),
                            Int(result.dropPoints)
                        )
                    )
                }
            }
            .padding(FieldLayout.screenInset)
        }
        .fieldPageBackground()
        .navigationTitle(String(localized: "REM Trend"))
    }

    /// Bare bar chart section: a section header over the chart, with no card
    /// surface around either.
    private var chartSection: some View {
        VStack(alignment: .leading, spacing: FieldLayout.spacing8) {
            Text(String(localized: "REM share"))
                .font(FieldType.title)
                .foregroundStyle(FieldPalette.labelPrimary)
            InspectableBarChart(
                title: String(localized: "REM share"),
                unit: String(localized: "%"),
                tint: FieldPalette.indigo,
                points: series.map { InspectableBarChart.BarPoint(day: $0.date, value: $0.value) }
            )
        }
    }

    /// Percent value for a REM-share figure.
    private func percentValue(_ percent: Double) -> String {
        String(
            format: NSLocalizedString("%d%%", comment: "REM share percent"),
            Int(percent)
        )
    }
}
