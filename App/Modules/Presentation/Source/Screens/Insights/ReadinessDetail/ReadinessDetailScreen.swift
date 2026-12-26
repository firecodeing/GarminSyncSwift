import Domain
import SwiftUI

/// Readiness detail per the Vital redesign (plan section 5.9): the hero
/// card (score of 100, band badge, strongest-component takeaway), the
/// five weighted component rows as a StatRow-style list inside a card,
/// and an insight card restating the band in plain language. No data
/// change — the screen still receives the `ReadinessScore` result. The
/// page mounts the insights mesh through `cardPageBackground` (AC-M1).
struct ReadinessDetailScreen: View {
    let readiness: ReadinessScore

    var body: some View {
        let rows = InsightsCardContent.readinessComponentRows(for: readiness)
        return ScrollView {
            VStack(alignment: .leading, spacing: VitalLayout.sectionGap) {
                MetricCard(
                    label: String(localized: "Readiness"),
                    value: "\(readiness.score)",
                    unit: String(localized: "of 100"),
                    badge: InsightsCardContent.readinessBandBadge(for: readiness.band),
                    chart: { EmptyView() },
                    takeaway: InsightsCardContent.readinessTakeaway(for: readiness)
                )
                componentsCard(rows: rows)
                InsightCard(
                    accent: VitalPalette.ready,
                    leadIn: String(localized: "What this means:"),
                    message: InsightsCardContent.readinessInsightMessage(for: readiness)
                )
            }
            .padding(VitalLayout.pageInsets)
        }
        .cardPageBackground(.insights)
        .navigationTitle(String(localized: "Readiness"))
    }

    /// The five weighted components as a StatRow-style list: label with
    /// weight on the left, sub-score of 100 on the right, hairline
    /// dividers between the rows.
    private func componentsCard(rows: [InsightsCardContent.ReadinessComponentRow]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(String(localized: "Components"))
                .font(VitalType.metric)
                .foregroundStyle(VitalPalette.ink)
                .padding(.bottom, 8)
            ForEach(rows.indices, id: \.self) { index in
                let row = rows[index]
                HStack(alignment: .firstTextBaseline) {
                    Text(row.label)
                        .font(VitalType.bodyText)
                        .foregroundStyle(VitalPalette.ink2)
                    Spacer()
                    Text(row.value)
                        .font(VitalType.statValue.monospacedDigit())
                        .foregroundStyle(VitalPalette.ink)
                }
                .padding(.vertical, 10)
                if index < rows.count - 1 {
                    Rectangle()
                        .fill(VitalPalette.hairline)
                        .frame(height: 1)
                }
            }
        }
        .padding(VitalLayout.cardPadding)
        .background(VitalPalette.card)
        .clipShape(RoundedRectangle(cornerRadius: VitalLayout.cardRadius))
        .overlay(
            RoundedRectangle(cornerRadius: VitalLayout.cardRadius)
                .strokeBorder(VitalPalette.hairline)
        )
        .vitalCardShadow()
    }
}
