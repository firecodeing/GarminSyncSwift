import Domain
import SwiftUI

/// REM Trend detail per the Vital redesign (plan section 5.9): the hero
/// card (last night's REM share, badge, REM-share bar chart over the
/// passed-in series, takeaway), the baseline and drop StatRow, and an
/// insight card restating the finding in plain language. The page mounts
/// the sleep mesh through `cardPageBackground` (AC-M1).
struct RemTrendDetailScreen: View {
    let series: [ChartPoint]
    let result: RemTrendResult

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: VitalLayout.sectionGap) {
                MetricCard(
                    label: String(localized: "REM share"),
                    value: "\(Int(result.lastRemPercent))",
                    unit: String(localized: "%"),
                    badge: InsightsCardContent.remTrendBadge(for: result),
                    chart: {
                        MetricBarChart(
                            title: String(localized: "REM share"),
                            unit: String(localized: "%"),
                            accent: VitalPalette.sleepRem,
                            points: series
                        )
                    },
                    takeaway: InsightsCardContent.remTrendTakeaway(for: result),
                    statRow: StatRow(
                        .init(
                            label: String(localized: "30-night baseline"),
                            value: "\(Int(result.baselineRemPercent))",
                            unit: String(localized: "%")
                        ),
                        .init(
                            label: String(localized: "Drop vs baseline"),
                            value: "\(Int(result.dropPoints))",
                            unit: String(localized: "pts")
                        )
                    )
                )
                InsightCard(
                    accent: VitalPalette.sleepRem,
                    leadIn: String(localized: "What this means:"),
                    message: InsightsCardContent.remTrendInsightMessage(for: result)
                )
            }
            .padding(VitalLayout.pageInsets)
        }
        .cardPageBackground(.sleep)
        .navigationTitle(String(localized: "REM Trend"))
    }
}
