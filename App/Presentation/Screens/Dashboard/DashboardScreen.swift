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
                greetingBlock
                connectionWarningContent
                goalGaugeSection
                readinessBannerSection
                sleepCard
                stressCard
                hrvCard
                bodyBatteryCard
                heartRateEntryRow
                liveMetricsEntryRow
            }
            .padding(VitalLayout.pageInsets)
        }
        // AC-M1: porcelain base, the dashboard mesh on top of it, content
        // above — the mesh stays beneath all content and out of VoiceOver.
        .cardPageBackground(.dashboard)
        // The dashboard renders the HTML-composed in-content greeting
        // block (AC-P1); no native large-title header. The sync toolbar
        // button is retained functionality.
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

    /// The composed greeting block at the top of the scroll content (the
    /// HTML `.greet`): the 28 pt greeting, the 15 pt date beneath it,
    /// and the sync chip below — one in-content block, no native
    /// navigation title. Padded to the HTML `.greet` rhythm: 8 pt top
    /// padding, and a 22 pt gap to the gauge (the `.greet` 16 px
    /// padding-bottom plus the `.goal-single` 6 px margin-top — the
    /// stack's 14 pt spacing contributes, the remainder is padding).
    private var greetingBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(viewModel.greeting)
                .font(VitalType.hero)
                .tracking(VitalType.displayTracking(forSize: 28))
                .foregroundStyle(VitalPalette.ink)
            Text(viewModel.todayTitle)
                .font(VitalType.bodyText)
                .foregroundStyle(VitalPalette.ink2)
                .padding(.top, 2)
            SyncChip(lastSync: viewModel.myDayStats.lastSyncDate)
                .padding(.top, 10)
        }
        .padding(.top, 8)
        .padding(.bottom, 8)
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
            .vitalCardShadow()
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
            VStack(spacing: 10) {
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
        // The HTML `.goal-single` margin-bottom 16: the stack's 14 pt
        // spacing contributes, the remainder as bottom padding (the
        // banner itself has no extra top margin).
        .padding(.bottom, 2)
    }

    /// One legend item (the HTML `.goal-legend`): a 9 × 9 pt rounded-square
    /// dot (radius 3) plus the 12 pt semibold `ink2` value-vs-goal text.
    private func legendItem(dot: Color, text: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3)
                .fill(dot)
                .frame(width: 9, height: 9)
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

    /// Sleep card: last night's asleep duration as h/m value parts (the
    /// HTML `7h 42m` grammar) with the deep-sleep secondary line, the
    /// score-plus-band badge, the stage strip mini and the
    /// deep-sleep-position takeaway.
    private var sleepCard: some View {
        MetricCard(
            label: String(localized: "Sleep"),
            value: viewModel.sleepValueParts == nil ? viewModel.sleepValue : nil,
            valueParts: viewModel.sleepValueParts,
            secondaryLine: viewModel.deepSleepLine,
            badge: viewModel.sleepBadge,
            chart: {
                SleepStageStripView(
                    segments: viewModel.sleepStripSegments,
                    showsTimeTicks: false
                )
            },
            takeaway: viewModel.sleepTakeaway,
            destination: SleepDetailScreen(viewModel: sleepDetailViewModel)
        )
    }

    /// Stress card: today's average with the category badge, the banded
    /// axis-free bar chart of today's samples and the spike-bucket
    /// takeaway.
    private var stressCard: some View {
        MetricCard(
            label: String(localized: "Stress"),
            value: viewModel.stressValue,
            unit: String(localized: "avg"),
            badge: viewModel.stressBadge,
            chart: {
                StressLevelBarChart(
                    title: String(localized: "Stress"),
                    points: viewModel.todaysStressPoints,
                    isCompact: true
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
            label: String(localized: "HRV balance"),
            value: viewModel.hrvValue,
            unit: String(localized: "ms"),
            badge: viewModel.hrvBadge,
            chart: {
                if let baseline = viewModel.hrvBaseline {
                    HrvBalanceGauge(
                        baseline: baseline,
                        lastNightAverage: viewModel.hrvLastNightAverage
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
    /// the smoothed axis-free area chart of today's samples and the
    /// overnight-high takeaway.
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
                    yDomain: 0...100,
                    isCompact: true
                )
            },
            takeaway: viewModel.bodyBatteryTakeaway,
            destination: BodyBatteryDetailScreen(viewModel: bodyBatteryDetailViewModel)
        )
    }

    /// The minimal Heart Rate entry row (D-ENTRIES) — the only parity
    /// deviation on this screen, keeping the detail reachable.
    private var heartRateEntryRow: some View {
        DashboardEntryRow(
            label: String(localized: "Heart Rate"),
            destination: HeartRateDetailScreen(viewModel: heartRateDetailViewModel)
        )
    }

    /// The minimal Live Metrics entry row (D-ENTRIES).
    private var liveMetricsEntryRow: some View {
        DashboardEntryRow(
            label: String(localized: "Live Metrics"),
            destination: LiveScreen(viewModel: liveViewModel)
        )
    }
}
