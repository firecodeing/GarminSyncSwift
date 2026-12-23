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
        ZStack(alignment: .top) {
            // Applied here (outermost) so the gradient extends under the
            // status bar and the transparent navigation bar.
            FieldMeshGradient()
                .ignoresSafeArea()
            summaryContent
        }
        .fieldPageBackground()
        .transparentNavigationBar()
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

    /// Custom header: the time-of-day greeting plus today's date, with the
    /// last-sync date as subtitle (D9), replacing the navigation title.
    private var header: some View {
        VStack(alignment: .leading, spacing: FieldLayout.spacing4) {
            Text(viewModel.greeting)
                .font(FieldType.display)
                .foregroundStyle(FieldPalette.labelPrimary)
            Text(viewModel.todayTitle)
                .font(FieldType.title)
                .foregroundStyle(FieldPalette.labelSecondary)
            if let syncSubtitle = viewModel.syncSubtitle {
                Text(syncSubtitle)
                    .font(FieldType.caption)
                    .foregroundStyle(FieldPalette.labelSecondary)
            }
        }
    }

    /// The disconnected state: bare centered content on the page background,
    /// no card. Synced data below always renders, connected or not.
    @ViewBuilder
    private var connectionWarningContent: some View {
        if let warning = viewModel.connectionWarning {
            VStack(spacing: FieldLayout.spacing12) {
                Image(systemName: warning.systemImage)
                    .font(FieldType.title)
                    .foregroundStyle(FieldPalette.orange)
                Text(warning.title)
                    .font(FieldType.title)
                    .foregroundStyle(FieldPalette.labelPrimary)
                Text(warning.message)
                    .font(FieldType.body)
                    .foregroundStyle(FieldPalette.labelSecondary)
                Button(String(localized: "Open Settings")) {
                    selectedTab = .settings
                }
                .prominentGlassButtonStyle()
            }
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
        }
    }

    /// Readiness hero: the composite score as a HeroMetric with the band
    /// pill, tappable end to end into the Readiness detail screen. While no
    /// score is computable yet, a static row explains that the baseline is
    /// still being collected.
    @ViewBuilder
    private var readinessHero: some View {
        if let readiness = viewModel.readiness {
            NavigationLink {
                ReadinessDetailScreen(readiness: readiness)
            } label: {
                VStack(alignment: .leading, spacing: FieldLayout.spacing8) {
                    HeroMetric(
                        label: String(localized: "Readiness"),
                        value: "\(readiness.score)"
                    )
                    if let bandLabel = viewModel.readinessBandLabel, let bandTint = viewModel.readinessBandTint {
                        StatusPill(
                            label: bandLabel,
                            tint: bandTint
                        )
                    }
                }
                .contentShape(Rectangle())
            }
        } else {
            MetricRow(
                title: String(localized: "Readiness"),
                value: String(localized: "Collecting baseline")
            )
        }
    }

    /// Quick stats: the four headline numbers of the day in a two-column
    /// grid so each value stays readable at every width.
    private var quickStats: some View {
        MetricsGrid(
            columns: 2,
            cells: [
                .init(label: String(localized: "Steps"), value: viewModel.stepsValue),
                .init(label: String(localized: "Active Cal"), value: viewModel.activeCaloriesValue),
                .init(label: String(localized: "Heart Rate"), value: viewModel.heartRateValue),
                .init(label: String(localized: "Body Battery"), value: viewModel.bodyBatteryValue),
            ]
        )
    }

    /// Metric list in My Day order: Activity, Heart Rate, Live Metrics,
    /// then Sleep, Body Battery, Stress and HRV. Each row pushes its detail
    /// screen; missing data renders as an em dash, never a fabricated value.
    private var metricList: some View {
        VStack(spacing: 0) {
            MetricRow(
                title: String(localized: "Activity"),
                value: viewModel.stepsValue,
                systemImage: "flame.fill",
                destination: ActivityDetailScreen(viewModel: activityDetailViewModel),
                showsDivider: true
            )
            MetricRow(
                title: String(localized: "Heart Rate"),
                value: viewModel.heartRateValue,
                systemImage: "heart.fill",
                destination: HeartRateDetailScreen(viewModel: heartRateDetailViewModel),
                showsDivider: true
            )
            MetricRow(
                title: String(localized: "Live Metrics"),
                value: String(localized: "Real-time"),
                systemImage: "waveform",
                destination: LiveScreen(viewModel: liveViewModel),
                showsDivider: true
            )
            MetricRow(
                title: String(localized: "Sleep"),
                value: viewModel.sleepRowValue,
                systemImage: "moon.fill",
                destination: SleepDetailScreen(viewModel: sleepDetailViewModel),
                showsDivider: true
            )
            MetricRow(
                title: String(localized: "Body Battery"),
                value: viewModel.bodyBatteryValue,
                systemImage: viewModel.bodyBatterySymbol,
                destination: BodyBatteryDetailScreen(viewModel: bodyBatteryDetailViewModel),
                showsDivider: true
            )
            MetricRow(
                title: String(localized: "Stress"),
                value: viewModel.stressRowValue,
                systemImage: "waveform.path",
                destination: StressDetailScreen(viewModel: stressDetailViewModel),
                showsDivider: true
            )
            MetricRow(
                title: String(localized: "HRV"),
                value: viewModel.hrvRowValue,
                systemImage: "heart.circle.fill",
                destination: HrvDetailScreen(viewModel: hrvDetailViewModel)
            )
        }
    }

    private var summaryContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FieldLayout.sectionGap) {
                header
                connectionWarningContent
                readinessHero
                quickStats
                metricList
            }
            .padding(FieldLayout.screenInset)
        }
    }
}
