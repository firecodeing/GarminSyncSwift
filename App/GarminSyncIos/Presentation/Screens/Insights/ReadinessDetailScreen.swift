import SwiftUI

/// Readiness detail page: the composite ring plus the five weighted
/// component cards (HRV, resting HR, sleep, load, recovery).
struct ReadinessDetailScreen: View {
    let readiness: ReadinessScore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                CardSurface {
                    ReadinessRingView(score: readiness.score, band: readiness.band)
                        .frame(maxWidth: .infinity)
                }
                componentCard(
                    title: String(localized: "HRV"),
                    subScore: readiness.hrvSubScore,
                    weight: 30,
                    tint: Color(.systemPurple)
                )
                componentCard(
                    title: String(localized: "Resting HR"),
                    subScore: readiness.rhrSubScore,
                    weight: 20,
                    tint: Color(.systemRed)
                )
                componentCard(
                    title: String(localized: "Sleep"),
                    subScore: readiness.sleepSubScore,
                    weight: 25,
                    tint: Color(.systemIndigo)
                )
                componentCard(
                    title: String(localized: "Load"),
                    subScore: readiness.loadSubScore,
                    weight: 15,
                    tint: Color(.systemOrange)
                )
                componentCard(
                    title: String(localized: "Recovery"),
                    subScore: readiness.recoverySubScore,
                    weight: 10,
                    tint: Color(.systemTeal)
                )
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(String(localized: "Readiness"))
    }

    /// One weighted component: tinted badge, title, sub-score, and weight.
    private func componentCard(title: String, subScore: Int, weight: Int, tint: Color) -> some View {
        CardSurface {
            HStack(spacing: 12) {
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(width: 40, height: 40)
                    .background(tint, in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(
                        String(
                            format: NSLocalizedString("%d of 100", comment: "Component sub-score"),
                            subScore
                        )
                    )
                    .font(.title2.bold())
                    Text(
                        String(
                            format: NSLocalizedString("%d%% weight", comment: "Component weight"),
                            weight
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Spacer()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(subScore) \(weight)%")
    }
}
