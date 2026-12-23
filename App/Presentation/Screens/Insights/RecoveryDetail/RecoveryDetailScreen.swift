import Domain
import SwiftUI

/// Recovery Gap detail page for the Field Instrument redesign: the 30-night
/// nocturnal-HRV baseline as a hero metric, the bare nightly-median line
/// chart for the last 30 nights with tap/scrub inspection, and the
/// suppressed-night count as a metric row.
struct RecoveryDetailScreen: View {
    let series: [ChartPoint]
    let result: RecoveryGapResult

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FieldLayout.sectionGap) {
                HeroMetric(
                    label: String(localized: "Nocturnal HRV"),
                    value: "\(Int(result.baselineHrv))",
                    unit: String(localized: "ms"),
                    caption: String(localized: "30-night baseline")
                )
                chartSection
                MetricRow(
                    title: String(localized: "Suppressed nights · last 7 days"),
                    value: "\(result.suppressedNights)"
                )
            }
            .padding(FieldLayout.screenInset)
        }
        .fieldPageBackground()
        .navigationTitle(String(localized: "Recovery Gap"))
    }

    /// Bare line chart section: a section header over the chart, with no
    /// card surface around either.
    private var chartSection: some View {
        VStack(alignment: .leading, spacing: FieldLayout.spacing8) {
            Text(String(localized: "Nocturnal HRV"))
                .font(FieldType.title)
                .foregroundStyle(FieldPalette.labelPrimary)
            InspectableLineChart(
                points: series.map {
                    InspectableLineChart.LinePoint(timestamp: $0.date, value: $0.value)
                },
                unit: String(localized: "ms"),
                tint: FieldPalette.teal
            )
        }
    }
}
