import Domain
import SwiftUI

/// Insights list per the Vital redesign (plan section 5.8): while the
/// baseline is incomplete, the baseline progress sits in card style; once
/// complete, the readiness card (the stage-1 GaugeRingView with band and
/// takeaway, pushing the readiness detail) and the training load card
/// (ACWR value, band badge, workload chart, and the contested-ACWR caveat
/// kept verbatim as an insight-card body), plus the sleep and activity
/// insight cards — each a MetricCard with value, badge, chart slot and
/// takeaway, pushing its detail page where one exists. Empty-state and
/// pull-to-refresh behavior unchanged. The page mounts the insights mesh
/// through `cardPageBackground` (AC-M1).
@MainActor
struct InsightsScreen: View {
    @ObservedObject var viewModel: InsightsScreenViewModel

    var body: some View {
        Group {
            if let snapshot = viewModel.snapshot, !snapshot.isEmpty {
                content(for: snapshot)
            } else {
                statusContent
            }
        }
        .cardPageBackground(.insights)
        .navigationTitle(String(localized: "Insights"))
        .task {
            viewModel.load()
        }
    }

    /// Scrollable content with pull-to-refresh; delivery is on-demand only
    /// (D3) — there is no automatic or background refresh.
    @ViewBuilder
    private func content(for snapshot: InsightsSnapshot) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: VitalLayout.sectionGap) {
                if !snapshot.baselineComplete {
                    // While the baseline is incomplete the progress sits in
                    // place of the readiness card and the insight lists, so
                    // no insight renders with a fabricated baseline.
                    baselineProgressCard(days: snapshot.baselineDays, target: snapshot.baselineTargetDays)
                } else {
                    if let readiness = snapshot.readiness {
                        readinessCard(readiness: readiness)
                    }
                    if let load = snapshot.trainingLoad {
                        trainingLoadSection(result: load, snapshot: snapshot)
                    }
                    let hasSleep = viewModel.hasSleepInsights(for: snapshot)
                    let hasActivity = viewModel.hasActivityInsights(for: snapshot)
                    if !hasSleep && !hasActivity {
                        switch viewModel.placeholderKind(for: snapshot) {
                        case .balanced:
                            balancedPlaceholder
                        case .insufficientData:
                            insufficientDataPlaceholder
                        case .noRecordedActivity:
                            noRecordedActivityPlaceholder
                        }
                    } else {
                        InsightsCards(snapshot: snapshot, viewModel: viewModel)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(VitalLayout.pageInsets)
        }
        .refreshable {
            viewModel.load()
        }
    }

    /// Loading and empty states, in the page flow below the navigation
    /// bar.
    private var statusContent: some View {
        ScrollView {
            VStack(spacing: VitalLayout.cardGap) {
                if viewModel.isLoading {
                    ProgressView()
                        .tint(VitalPalette.ready)
                } else {
                    Text(String(localized: "No synced data yet"))
                        .font(VitalType.bodyText)
                        .foregroundStyle(VitalPalette.ink2)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(VitalLayout.pageInsets)
        }
    }

    // MARK: - Readiness and training load

    /// The readiness card: the GaugeRingView with the band badge and the
    /// strongest-component takeaway, tappable to the readiness detail.
    private func readinessCard(readiness: ReadinessScore) -> some View {
        NavigationLink {
            ReadinessDetailScreen(readiness: readiness)
        } label: {
            VStack(spacing: 12) {
                GaugeRingView(score: readiness.score)
                InsightsCardContent.readinessBandBadge(for: readiness.band)
                Text(InsightsCardContent.readinessTakeaway(for: readiness))
                    .font(VitalType.takeaway)
                    .foregroundStyle(VitalPalette.ink2)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(VitalLayout.cardPadding)
            .background(VitalPalette.card)
            .clipShape(RoundedRectangle(cornerRadius: VitalLayout.cardRadius))
            .overlay(
                RoundedRectangle(cornerRadius: VitalLayout.cardRadius)
                    .strokeBorder(VitalPalette.hairline)
            )
            .vitalCardShadow()
        }
        .buttonStyle(.plain)
    }

    /// Baseline progress in card style, shown while fewer than the target
    /// days of data exist — no insight renders with a fabricated baseline.
    private func baselineProgressCard(days: Int, target: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "Collecting baseline"))
                .font(VitalType.cardValue)
                .foregroundStyle(VitalPalette.ink)
            Text(viewModel.baselineProgressText(days: days, target: target))
                .font(VitalType.bodyText)
                .foregroundStyle(VitalPalette.ink2)
            ProgressView(value: viewModel.baselineProgressFraction(days: days, target: target))
                .tint(VitalPalette.ready)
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

    /// The A1 training load card: ACWR value, band badge, the workload
    /// bar chart over `workloadDays`, and the band takeaway — tappable to
    /// the training load detail — with the contested-ACWR caveat kept
    /// verbatim as an insight-card body beneath it.
    @ViewBuilder
    private func trainingLoadSection(result: TrainingLoadResult, snapshot: InsightsSnapshot) -> some View {
        VStack(alignment: .leading, spacing: VitalLayout.cardGap) {
            MetricCard(
                label: String(localized: "Training Load"),
                value: viewModel.trainingLoadValue(for: result),
                badge: InsightsCardContent.trainingLoadBadge(for: result),
                chart: {
                    MetricBarChart(
                        title: String(localized: "Daily workload"),
                        unit: String(localized: "min"),
                        accent: MetricAccent.activity.color,
                        points: snapshot.workloadDays
                    )
                },
                takeaway: InsightsCardContent.trainingLoadTakeaway(for: result),
                showsMore: true,
                destination: TrainingLoadDetailScreen(series: snapshot.workloadDays, result: result)
            )
            InsightCard(
                accent: VitalPalette.ink3,
                leadIn: String(localized: "Note"),
                message: InsightsCardContent.acwrCaveat
            )
        }
    }

    // MARK: - Placeholders and headers

    /// Empty state shown when no insight fired.
    private var balancedPlaceholder: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "All metrics balanced"))
                .font(VitalType.cardValue)
                .foregroundStyle(VitalPalette.ink)
            Text(
                String(localized: "Sleep and activity trends are consistent with your baseline.")
            )
            .font(VitalType.bodyText)
            .foregroundStyle(VitalPalette.ink2)
        }
    }

    /// Empty state shown when the week-scale computers had no activity
    /// minute input: an honest "not enough data" instead of a balanced
    /// trends claim.
    private var insufficientDataPlaceholder: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "Not enough data yet"))
                .font(VitalType.cardValue)
                .foregroundStyle(VitalPalette.ink)
            Text(
                String(localized: "Insights need daily activity minutes, which aren't in your synced data.")
            )
            .font(VitalType.bodyText)
            .foregroundStyle(VitalPalette.ink2)
        }
    }

    /// Empty state shown when the trailing week was recorded but every day
    /// is a rest day: no activity minutes exist, so no trend can be
    /// verified and the balanced claim stays hidden.
    private var noRecordedActivityPlaceholder: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "No activity recorded"))
                .font(VitalType.cardValue)
                .foregroundStyle(VitalPalette.ink)
            Text(
                String(
                    localized: "No activity minutes recorded in the last 7 days, so activity trends can't be compared."
                )
            )
            .font(VitalType.bodyText)
            .foregroundStyle(VitalPalette.ink2)
        }
    }
}
