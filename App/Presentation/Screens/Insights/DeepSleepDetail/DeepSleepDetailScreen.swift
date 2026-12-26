import Domain
import SwiftUI

/// Deep Sleep Debt detail per the Vital redesign (plan section 5.9): the
/// hero card (deficit minutes, badge, deep-minutes bar chart over the
/// passed-in series, takeaway), the 7-night average vs baseline StatRow,
/// and an insight card restating the finding in plain language. The page
/// mounts the sleep mesh through `cardPageBackground` (AC-M1).
struct DeepSleepDetailScreen: View {
    let series: [ChartPoint]
    let result: DeepSleepDebtResult

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: VitalLayout.sectionGap) {
                MetricCard(
                    label: String(localized: "Deep sleep deficit"),
                    value: "\(Int(result.deficitMinutes))",
                    unit: String(localized: "min"),
                    badge: InsightsCardContent.deepSleepDebtBadge(for: result),
                    chart: {
                        MetricBarChart(
                            title: String(localized: "Deep sleep minutes"),
                            unit: String(localized: "min"),
                            accent: VitalPalette.sleepDeep,
                            points: series
                        )
                    },
                    takeaway: InsightsCardContent.deepSleepDebtTakeaway(for: result),
                    statRow: StatRow(
                        .init(
                            label: String(localized: "7-night average"),
                            value: "\(Int(result.averageDeepMinutes))",
                            unit: String(localized: "min")
                        ),
                        .init(
                            label: String(localized: "Baseline"),
                            value: "\(Int(result.baselineDeepMinutes))",
                            unit: String(localized: "min")
                        )
                    )
                )
                InsightCard(
                    accent: VitalPalette.sleepDeep,
                    leadIn: String(localized: "What this means:"),
                    message: InsightsCardContent.deepSleepDebtInsightMessage(for: result)
                )
            }
            .padding(VitalLayout.pageInsets)
        }
        .cardPageBackground(.sleep)
        .navigationTitle(String(localized: "Deep Sleep Debt"))
    }
}
