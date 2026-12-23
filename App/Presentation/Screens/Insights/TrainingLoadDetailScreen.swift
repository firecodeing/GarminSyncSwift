import Domain
import SwiftUI

/// Training Load detail page for the Field Instrument redesign: the ACWR as
/// a hero metric with the band pill, the bare daily-workload bar chart for
/// the trailing 28 days with tap/scrub inspection, the acute and chronic
/// mean workloads as metric rows, and the caveat that ACWR is scientifically
/// contested and is not an injury predictor.
struct TrainingLoadDetailScreen: View {
    let series: [ChartPoint]
    let result: TrainingLoadResult

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FieldLayout.sectionGap) {
                VStack(alignment: .leading, spacing: FieldLayout.spacing8) {
                    HeroMetric(
                        label: String(localized: "ACWR"),
                        value: String(
                            format: NSLocalizedString("%.2f", comment: "ACWR ratio"),
                            result.acwr
                        )
                    )
                    StatusPill(label: AcwrBandMapper.label(for: result.band), tint: bandTint)
                }
                chartSection
                VStack(spacing: 0) {
                    MetricRow(
                        title: String(localized: "Acute workload · 7-day mean"),
                        value: minutesValue(result.acuteLoad),
                        showsDivider: true
                    )
                    MetricRow(
                        title: String(localized: "Chronic workload · 28-day mean"),
                        value: minutesValue(result.chronicLoad)
                    )
                }
                caveatText
            }
            .padding(FieldLayout.screenInset)
        }
        .fieldPageBackground()
        .navigationTitle(String(localized: "Training Load"))
    }

    /// Bare bar chart section: a section header over the chart, with no card
    /// surface around either.
    private var chartSection: some View {
        VStack(alignment: .leading, spacing: FieldLayout.spacing8) {
            Text(String(localized: "Daily workload"))
                .font(FieldType.title)
                .foregroundStyle(FieldPalette.labelPrimary)
            InspectableBarChart(
                title: String(localized: "Daily workload"),
                unit: String(localized: "min"),
                tint: FieldPalette.orange,
                points: series.map { InspectableBarChart.BarPoint(day: $0.date, value: $0.value) }
            )
        }
    }

    /// The contested-ACWR caveat as bare caption text.
    private var caveatText: some View {
        Text(String(localized: "ACWR is scientifically contested and is not an injury predictor."))
            .font(FieldType.caption)
            .foregroundStyle(FieldPalette.labelSecondary)
    }

    /// Pill tint for the ACWR band: a spike reads as a warning, a collapsed
    /// workload as caution, a sustainable ratio as positive.
    private var bandTint: StatusPill.Tint {
        switch result.band {
        case .high:
            return .red
        case .low:
            return .amber
        case .sustainable:
            return .green
        case .intermediate:
            return .garminBlue
        }
    }

    /// Minutes value for a workload figure.
    private func minutesValue(_ minutes: Double) -> String {
        String(
            format: NSLocalizedString("%d min", comment: "Workload minutes"),
            Int(minutes)
        )
    }
}
