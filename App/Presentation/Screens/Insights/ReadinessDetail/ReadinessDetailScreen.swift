import Domain
import SwiftUI

/// Readiness detail page for the Field Instrument redesign: the composite
/// ring bare on the page background plus the five weighted components as
/// metric rows (HRV, resting HR, sleep, load, recovery).
struct ReadinessDetailScreen: View {
    let readiness: ReadinessScore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FieldLayout.sectionGap) {
                ReadinessRingView(score: readiness.score, band: readiness.band)
                    .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: FieldLayout.spacing8) {
                    Text(String(localized: "Components"))
                        .font(FieldType.title)
                        .foregroundStyle(FieldPalette.labelPrimary)
                    VStack(spacing: 0) {
                        componentRow(
                            title: String(localized: "HRV"),
                            subScore: readiness.hrvSubScore,
                            weight: 30,
                            showsDivider: true
                        )
                        componentRow(
                            title: String(localized: "Resting HR"),
                            subScore: readiness.rhrSubScore,
                            weight: 20,
                            showsDivider: true
                        )
                        componentRow(
                            title: String(localized: "Sleep"),
                            subScore: readiness.sleepSubScore,
                            weight: 25,
                            showsDivider: true
                        )
                        componentRow(
                            title: String(localized: "Load"),
                            subScore: readiness.loadSubScore,
                            weight: 15,
                            showsDivider: true
                        )
                        componentRow(
                            title: String(localized: "Recovery"),
                            subScore: readiness.recoverySubScore,
                            weight: 10
                        )
                    }
                }
            }
            .padding(FieldLayout.screenInset)
        }
        .fieldPageBackground()
        .navigationTitle(String(localized: "Readiness"))
    }

    /// One weighted component: the component name with its weight in the
    /// title, the sub-score of 100 as the row value.
    private func componentRow(
        title: String,
        subScore: Int,
        weight: Int,
        showsDivider: Bool = false
    ) -> some View {
        MetricRow(
            title: String(
                format: NSLocalizedString("%@ · %d%% weight", comment: "Component name and weight"),
                title,
                weight
            ),
            value: String(
                format: NSLocalizedString("%d of 100", comment: "Component sub-score"),
                subScore
            ),
            showsDivider: showsDivider
        )
    }
}
