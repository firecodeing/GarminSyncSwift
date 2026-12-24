import Foundation
import SwiftUI

@MainActor
struct DashboardScreen: View {
    @ObservedObject var viewModel: DashboardScreenViewModel
    @ObservedObject var liveViewModel: LiveScreenViewModel
    let activityDetailViewModel: ActivityDetailScreenViewModel
    let sleepDetailViewModel: SleepDetailScreenViewModel
    let stressDetailViewModel: StressDetailScreenViewModel
    let bodyBatteryDetailViewModel: BodyBatteryDetailScreenViewModel
    let heartRateDetailViewModel: HeartRateDetailScreenViewModel
    let hrvDetailViewModel: HrvDetailScreenViewModel
    @Binding var selectedTab: AppTab

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: VitalLayout.sectionGap) {
                dateRow
                connectionWarningContent
                goalGaugeSection
                readinessBannerSection
                sleepCard
                stressCard
                hrvCard
                bodyBatteryCard
                heartRateCard
                liveMetricsCard
            }
            .padding(VitalLayout.screenInset)
        }
        // AC-M1: porcelain base, the dashboard mesh on top of it, content
        // above — the mesh stays beneath all content and out of VoiceOver.
        .cardPageBackground(.dashboard)
        // AC-R1d (Q13): the native iOS large-title header carries the
        // greeting; the date and sync chip live in the first content row.
        .navigationTitle(viewModel.greeting)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Sync", systemImage: "arrow.triangle.2.circlepath") {
                    viewModel.sync()
                }
                .disabled(viewModel.syncDisabled)
                .prominentGlassButtonStyle()
            }
        }
        .task {
            viewModel.loadHealthStats()
        }
    }

    /// The first content row above the gauge (Q13 fallback — iOS 18 has
    /// no large-title subtitle API): the date line on the leading edge
    /// and the sync chip beside it, both scrolling away with the content.
    private var dateRow: some View {
        HStack {
            Text(viewModel.todayTitle)
                .font(VitalType.bodyText)
                .foregroundStyle(VitalPalette.ink2)
            Spacer()
            SyncChip(lastSync: viewModel.myDayStats.lastSyncDate)
        }
    }

    /// The disconnected state in card style; synced data below always
    /// renders, connected or not. Behavior unchanged.
    @ViewBuilder
    private var connectionWarningContent: some View {
        if let warning = viewModel.connectionWarning {
            VStack(spacing: VitalLayout.cardGap) {
                Image(systemName: warning.systemImage)
                    .font(VitalType.screenTitle)
                    .foregroundStyle(VitalPalette.stress)
                Text(warning.title)
                    .font(VitalType.metric)
                    .foregroundStyle(VitalPalette.ink)
                Text(warning.message)
                    .font(VitalType.bodyText)
                    .foregroundStyle(VitalPalette.ink2)
                Button(String(localized: "Open Settings")) {
                    selectedTab = .settings
                }
                .prominentGlassButtonStyle()
            }
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
            .padding(VitalLayout.cardPadding)
            .background(VitalPalette.card)
            .clipShape(RoundedRectangle(cornerRadius: VitalLayout.cardRadius))
            .overlay(
                RoundedRectangle(cornerRadius: VitalLayout.cardRadius)
                    .strokeBorder(VitalPalette.hairline)
            )
        }
    }

    /// The merged concentric goal gauge (Q15/Q16): outer arc active
    /// energy vs goal in battery gold, inner arc steps vs goal in energy
    /// green, the active-calories value inside, and the two-item legend
    /// below. Tapping the section pushes the activity detail — the gauge
    /// renders today's activity totals. The quick-stat grid is removed.
    private var goalGaugeSection: some View {
        NavigationLink {
            ActivityDetailScreen(viewModel: activityDetailViewModel)
        } label: {
            VStack(spacing: 12) {
                GoalGaugeView(
                    activeEnergy: viewModel.todaysActiveEnergy,
                    activeEnergyGoal: ActivityGoals.activeEnergyCalories,
                    steps: viewModel.todaysSteps,
                    stepsGoal: ActivityGoals.steps
                )
                HStack(spacing: 16) {
                    legendItem(dot: VitalPalette.battery, text: viewModel.activeEnergyLegend)
                    legendItem(dot: VitalPalette.energy, text: viewModel.stepsLegend)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// One legend item: a colored dot plus the value-vs-goal text.
    private func legendItem(dot: Color, text: String) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(dot)
                .frame(width: 7, height: 7)
            Text(text)
                .font(VitalType.caption)
                .monospacedDigit()
                .foregroundStyle(VitalPalette.ink2)
        }
    }

    /// The readiness option-D gradient banner (Q16), tappable to the
    /// readiness detail while a score exists; without a score it renders
    /// the collecting-baseline state (AC-R1c).
    @ViewBuilder
    private var readinessBannerSection: some View {
        if let readiness = viewModel.readiness {
            NavigationLink {
                ReadinessDetailScreen(readiness: readiness)
            } label: {
                ReadinessBanner(
                    score: readiness.score,
                    bandWord: viewModel.readinessBandLabel,
                    takeaway: viewModel.readinessTakeaway
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            ReadinessBanner(score: nil, bandWord: nil, takeaway: nil)
        }
    }

    /// Sleep card: last night's asleep duration with the deep-sleep
    /// secondary line, the score badge, the stage strip mini and the
    /// deep-sleep-position takeaway.
    private var sleepCard: some View {
        MetricCard(
            label: String(localized: "Sleep"),
            value: viewModel.sleepValue,
            secondaryLine: viewModel.deepSleepLine,
            badge: viewModel.sleepBadge,
            chart: {
                SleepStageStripView(
                    segments: SleepStageStripView.segments(from: viewModel.myDayStats.sleep.stageEvents),
                    showsTimeTicks: false
                )
            },
            takeaway: viewModel.sleepTakeaway,
            destination: SleepDetailScreen(viewModel: sleepDetailViewModel)
        )
    }

    /// Stress card: today's average with the category badge, the banded
    /// bar chart of today's samples and the spike-bucket takeaway.
    private var stressCard: some View {
        MetricCard(
            label: String(localized: "Stress"),
            value: viewModel.stressValue,
            badge: viewModel.stressBadge,
            chart: {
                StressLevelBarChart(
                    title: String(localized: "Stress"),
                    points: viewModel.todaysStressPoints
                )
            },
            takeaway: viewModel.stressTakeaway,
            destination: StressDetailScreen(viewModel: stressDetailViewModel)
        )
    }

    /// HRV card: last night's average with the status badge, the balance
    /// gauge in the chart slot (omitted when no baseline exists — a band
    /// is never fabricated) and the takeaway vs the baseline.
    private var hrvCard: some View {
        MetricCard(
            label: String(localized: "HRV"),
            value: viewModel.hrvValue,
            unit: String(localized: "ms"),
            badge: viewModel.hrvBadge,
            chart: {
                if let baseline = HrvBalanceGauge.baseline(from: viewModel.myDayStats.hrv.summary) {
                    HrvBalanceGauge(
                        baseline: baseline,
                        lastNightAverage: viewModel.myDayStats.hrv.summary?.lastNightAverage
                    )
                } else {
                    EmptyView()
                }
            },
            takeaway: viewModel.hrvTakeaway,
            destination: HrvDetailScreen(viewModel: hrvDetailViewModel)
        )
    }

    /// Body Battery card: the current level with the drain/charge badge,
    /// the smoothed area chart of today's samples and the overnight-high
    /// takeaway.
    private var bodyBatteryCard: some View {
        MetricCard(
            label: String(localized: "Body Battery"),
            value: viewModel.bodyBatteryValue,
            unit: String(localized: "%"),
            badge: viewModel.bodyBatteryBadge,
            chart: {
                SmoothAreaChart(
                    title: String(localized: "Body Battery"),
                    unit: String(localized: "%"),
                    accent: VitalPalette.battery,
                    points: viewModel.todaysBodyBatteryPoints,
                    yDomain: 0...100
                )
            },
            takeaway: viewModel.bodyBatteryTakeaway,
            destination: BodyBatteryDetailScreen(viewModel: bodyBatteryDetailViewModel)
        )
    }

    /// Heart Rate card: today's current value with the smoothed curve of
    /// today's samples. Keeps the heart-rate detail reachable from the
    /// dashboard (navigation preservation) — today-only per Q14.
    private var heartRateCard: some View {
        MetricCard(
            label: String(localized: "Heart Rate"),
            value: viewModel.heartRateValue,
            chart: {
                SmoothAreaChart(
                    title: String(localized: "Heart Rate"),
                    unit: String(localized: "bpm"),
                    accent: VitalPalette.heart,
                    points: viewModel.todaysHeartRatePoints
                )
            },
            destination: HeartRateDetailScreen(viewModel: heartRateDetailViewModel)
        )
    }

    /// The Live Metrics quiet card (A2) — the only chart-less card, kept
    /// reachable at the end of the dashboard.
    private var liveMetricsCard: some View {
        MetricCard(
            label: String(localized: "Live Metrics"),
            value: String(localized: "Real-time"),
            chart: { EmptyView() },
            destination: LiveScreen(viewModel: liveViewModel)
        )
    }
}
