import Domain
import SwiftUI

/// Training Load detail per the Vital redesign (plan section 5.9): the
/// hero card (ACWR value, band badge, daily-workload bar chart over the
/// passed-in series, band takeaway), the acute/chronic StatRow, and the
/// contested-ACWR caveat kept verbatim as an insight-card body. The page
/// mounts the activity mesh through `cardPageBackground` (AC-M1).
struct TrainingLoadDetailScreen: View {
    let series: [ChartPoint]
    let result: TrainingLoadResult

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: VitalLayout.sectionGap) {
                MetricCard(
                    label: String(localized: "ACWR"),
                    value: String(
                        format: NSLocalizedString("%.2f", comment: "ACWR ratio"),
                        result.acwr
                    ),
                    badge: InsightsCardContent.trainingLoadBadge(for: result),
                    chart: {
                        MetricBarChart(
                            title: String(localized: "Daily workload"),
                            unit: String(localized: "min"),
                            accent: MetricAccent.activity.color,
                            points: series
                        )
                    },
                    takeaway: InsightsCardContent.trainingLoadTakeaway(for: result),
                    statRow: StatRow(
                        .init(
                            label: String(localized: "Acute workload · 7-day mean"),
                            value: "\(Int(result.acuteLoad))",
                            unit: String(localized: "min")
                        ),
                        .init(
                            label: String(localized: "Chronic workload · 28-day mean"),
                            value: "\(Int(result.chronicLoad))",
                            unit: String(localized: "min")
                        )
                    )
                )
                InsightCard(
                    accent: MetricAccent.activity.color,
                    leadIn: String(localized: "Note"),
                    message: InsightsCardContent.acwrCaveat
                )
            }
            .padding(VitalLayout.pageInsets)
        }
        .cardPageBackground(.activity)
        .navigationTitle(String(localized: "Training Load"))
    }
}
