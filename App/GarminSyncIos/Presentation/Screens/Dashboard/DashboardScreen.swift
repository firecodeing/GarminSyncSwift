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
            Text(greeting)
                .font(FieldType.display)
                .foregroundStyle(FieldPalette.labelPrimary)
            Text(DateFormatters.dayTitle(Date()))
                .font(FieldType.title)
                .foregroundStyle(FieldPalette.labelSecondary)
            if let lastSyncDate = viewModel.myDayStats.lastSyncDate {
                Text("Synced \(DateFormatters.headerDate(lastSyncDate))")
                    .font(FieldType.caption)
                    .foregroundStyle(FieldPalette.labelSecondary)
            }
        }
    }

    /// Time-of-day greeting for the header.
    private var greeting: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<12:
            return String(localized: "Good morning")
        case 12..<17:
            return String(localized: "Good afternoon")
        default:
            return String(localized: "Good evening")
        }
    }

    /// The content of the connection warning shown while the watch is not
    /// connected.
    private struct ConnectionWarning {
        let systemImage: String
        let title: String
        let message: String
    }

    /// The connection warning shown while the watch is not connected:
    /// Bluetooth off (or unauthorized/unsupported) gets its own variant,
    /// every other state while disconnected is "watch not connected".
    /// Nil while connected, so no content renders.
    private var connectionWarning: ConnectionWarning? {
        guard viewModel.connectionState != .connected else { return nil }
        switch viewModel.bluetoothState {
        case .poweredOff, .unauthorized, .unsupported:
            return ConnectionWarning(
                systemImage: "antenna.radiowaves.left.and.right",
                title: String(localized: "Bluetooth Is Off"),
                message: String(localized: "Turn on Bluetooth to reconnect your watch and sync new data.")
            )
        default:
            return ConnectionWarning(
                systemImage: "figure.run.circle",
                title: String(localized: "Watch Not Connected"),
                message: String(localized: "Open Settings to reconnect your watch or sync your data.")
            )
        }
    }

    /// The disconnected state: bare centered content on the page background,
    /// no card. Synced data below always renders, connected or not.
    @ViewBuilder
    private var connectionWarningContent: some View {
        if let warning = connectionWarning {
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
                    StatusPill(
                        label: bandLabel(for: readiness.band),
                        tint: bandTint(for: readiness.band)
                    )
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

    private func bandLabel(for band: ReadinessBand) -> String {
        switch band {
        case .ready:
            return String(localized: "Ready")
        case .moderate:
            return String(localized: "Moderate")
        case .recover:
            return String(localized: "Recover")
        }
    }

    private func bandTint(for band: ReadinessBand) -> StatusPill.Tint {
        switch band {
        case .ready:
            return .green
        case .moderate:
            return .amber
        case .recover:
            return .red
        }
    }

    /// Quick stats row: the four headline numbers of the day side by side.
    private var quickStats: some View {
        MetricsGrid(
            columns: 4,
            cells: [
                .init(label: String(localized: "Steps"), value: stepsValue),
                .init(label: String(localized: "Active Cal"), value: activeCaloriesValue),
                .init(label: String(localized: "Heart Rate"), value: heartRateValue),
                .init(label: String(localized: "Body Battery"), value: bodyBatteryValue),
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
                value: stepsValue,
                systemImage: "flame.fill",
                destination: ActivityDetailScreen(viewModel: activityDetailViewModel),
                showsDivider: true
            )
            MetricRow(
                title: String(localized: "Heart Rate"),
                value: heartRateValue,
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
                value: sleepRowValue,
                systemImage: "moon.fill",
                destination: SleepDetailScreen(viewModel: sleepDetailViewModel),
                showsDivider: true
            )
            MetricRow(
                title: String(localized: "Body Battery"),
                value: bodyBatteryValue,
                systemImage: bodyBatterySymbol,
                destination: BodyBatteryDetailScreen(viewModel: bodyBatteryDetailViewModel),
                showsDivider: true
            )
            MetricRow(
                title: String(localized: "Stress"),
                value: stressRowValue,
                systemImage: "waveform.path",
                destination: StressDetailScreen(viewModel: stressDetailViewModel),
                showsDivider: true
            )
            MetricRow(
                title: String(localized: "HRV"),
                value: hrvRowValue,
                systemImage: "pulse",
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

    private var stepsValue: String {
        guard let steps = viewModel.latestActivityTotal?.steps else { return "—" }
        return NumberFormatters.integer(steps)
    }

    private var activeCaloriesValue: String {
        guard let activeCalories = viewModel.latestActivityTotal?.activeCalories else { return "—" }
        return NumberFormatters.decimal1(activeCalories)
    }

    private var heartRateValue: String {
        guard let point = viewModel.lastHeartRate else { return "—" }
        return String(format: NSLocalizedString("%d bpm", comment: "Heart rate in beats per minute"), point.heartRate)
    }

    private var bodyBatteryValue: String {
        guard let level = viewModel.myDayStats.bodyBattery.currentLevel else { return "—" }
        return "\(level)"
    }

    private var bodyBatterySymbol: String? {
        viewModel.myDayStats.bodyBattery.currentLevel.map {
            BatterySymbolMapper.batterySymbol(for: $0)
        }
    }

    private var sleepRowValue: String {
        let score = viewModel.myDayStats.sleep.session?.overallScore
            ?? viewModel.myDayStats.sleep.assessment?.overallScore
        guard let score else { return "—" }
        return String(format: NSLocalizedString("Score %d", comment: "Sleep score"), score)
    }

    private var stressRowValue: String {
        guard let score = viewModel.myDayStats.stress.averageScore else { return "—" }
        return "\(score) · \(StressCategoryMapper.label(for: score))"
    }

    private var hrvRowValue: String {
        guard
            let summary = viewModel.myDayStats.hrv.summary,
            let lastNight = summary.lastNightAverage else { return "—" }
        return "\(Int(lastNight.rounded())) ms · \(HrvStatusMapper.shortStatus(lastNight: lastNight, summary: summary))"
    }
}
