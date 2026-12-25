import Domain
import SwiftUI

/// Intensity Distribution detail per the Vital redesign (plan section
/// 5.9): the hero card (weekly vigorous share, badge, the combined
/// moderate-plus-vigorous stacked bar chart over the passed-in series,
/// takeaway), the weekly totals StatRow, and an insight card restating
/// the finding in plain language. The page mounts the activity mesh
/// through `cardPageBackground` (AC-M1).
struct IntensityDetailScreen: View {
    let series: [DailyIntensity]
    let result: IntensityResult

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: VitalLayout.sectionGap) {
                MetricCard(
                    label: String(localized: "Vigorous share"),
                    value: "\(Int(result.vigorousPercent))",
                    unit: String(localized: "%"),
                    badge: InsightsCardContent.intensityBadge(for: result),
                    chart: { IntensityCharts(days: series) },
                    takeaway: InsightsCardContent.intensityTakeaway(for: result),
                    statRow: StatRow(
                        .init(
                            label: String(localized: "Moderate total"),
                            value: "\(Int(result.totalModerateMinutes))",
                            unit: String(localized: "min")
                        ),
                        .init(
                            label: String(localized: "Vigorous total"),
                            value: "\(Int(result.totalVigorousMinutes))",
                            unit: String(localized: "min")
                        )
                    )
                )
                InsightCard(
                    accent: MetricAccent.activity.color,
                    leadIn: String(localized: "What this means:"),
                    message: InsightsCardContent.intensityInsightMessage(for: result)
                )
            }
            .padding(VitalLayout.pageInsets)
        }
        .cardPageBackground(.activity)
        .navigationTitle(String(localized: "Intensity Distribution"))
    }
}
