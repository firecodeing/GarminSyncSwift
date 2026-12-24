import Domain
import SwiftUI

/// Recovery Gap detail per the Vital redesign (plan section 5.9): the
/// hero card (30-night nocturnal-HRV baseline, badge, nightly-median
/// line chart over the passed-in series, takeaway), the suppressed-night
/// StatRow, and an insight card restating the finding in plain language.
/// The page mounts the HRV mesh through `cardPageBackground` (AC-M1).
struct RecoveryDetailScreen: View {
    let series: [ChartPoint]
    let result: RecoveryGapResult

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: VitalLayout.sectionGap) {
                MetricCard(
                    label: String(localized: "Nocturnal HRV"),
                    value: "\(Int(result.baselineHrv))",
                    unit: String(localized: "ms"),
                    badge: InsightsCardContent.recoveryGapBadge(for: result),
                    chart: {
                        TrendLineChart(
                            title: String(localized: "Nocturnal HRV"),
                            unit: String(localized: "ms"),
                            accent: VitalPalette.hrv,
                            points: series,
                            showsEndDot: true
                        )
                    },
                    takeaway: InsightsCardContent.recoveryGapTakeaway(for: result)
                )
                StatRow(
                    .init(
                        label: String(localized: "Suppressed nights · last 7 days"),
                        value: "\(result.suppressedNights)"
                    )
                )
                InsightCard(
                    accent: VitalPalette.hrv,
                    leadIn: String(localized: "What this means:"),
                    message: InsightsCardContent.recoveryGapInsightMessage(for: result)
                )
            }
            .padding(VitalLayout.screenInset)
        }
        .cardPageBackground(.hrv)
        .navigationTitle(String(localized: "Recovery Gap"))
    }
}
