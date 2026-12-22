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
    let accentColor: Color
    @Binding var selectedTab: AppTab

    var body: some View {
        ZStack(alignment: .top) {
            // Applied here (outermost) so the gradient extends under the
            // status bar and the transparent navigation bar.
            PageMeshGradient(accent: accentColor)
                .ignoresSafeArea()
            summaryContent
        }
        .background(Color(.systemGroupedBackground))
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

    /// Custom large-title header: the title plus the sync-date subtitle
    /// (D9), replacing the navigation title on this screen.
    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Summary")
                .font(.largeTitle.bold())
            if let lastSyncDate = viewModel.myDayStats.lastSyncDate {
                Text("Synced \(DateFormatters.headerDate(lastSyncDate))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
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
    /// every other state while disconnected is "watch not connected"
    /// (assumption A1). Nil while connected, so no banner renders.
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

    /// Overview cards in the My Day order: Activity, Heart Rate, Live
    /// Metrics, then Sleep, Body Battery, Stress and HRV. VStack (not
    /// LazyVStack) so the stack fills the scroll view's width and proposes
    /// that full width to every card child. Synced data always renders,
    /// connected or not; the connection warning sits above the cards.
    private var summaryContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                if let warning = connectionWarning {
                    ConnectionWarningBanner(
                        systemImage: warning.systemImage,
                        title: warning.title,
                        message: warning.message,
                        actionTitle: String(localized: "Open Settings")
                    ) {
                        selectedTab = .settings
                    }
                }
                activityCard
                heartRateCard
                liveMetricsCard
                sleepCard
                bodyBatteryCard
                stressCard
                hrvCard
            }
            .padding()
        }
        .scrollContentBackground(.hidden)
    }

    /// The Activity card (D10): ONLY steps and active calories for the
    /// latest day. The rings, total calories, floors climbed and distance
    /// remain visible only on the Activity detail screen.
    private var activityCard: some View {
        CategoryCardView(
            destination: ActivityDetailScreen(viewModel: activityDetailViewModel),
            icon: "flame.fill",
            iconTint: Color(.systemOrange),
            title: "Activity"
        ) {
            if let total = viewModel.latestActivityTotal {
                HStack(alignment: .top, spacing: 24) {
                    metricColumn(
                        label: "Steps",
                        value: total.steps.map { NumberFormatters.integer($0) } ?? "—"
                    )
                    metricColumn(
                        label: "Active Cal",
                        value: total.activeCalories.map { NumberFormatters.decimal1($0) } ?? "—"
                    )
                }
            } else {
                Text("No synced data yet")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func metricColumn(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption)
            Text(value)
                .font(.title3.bold())
        }
    }

    @ViewBuilder
    private var heartRateCard: some View {
        if let point = viewModel.lastHeartRate {
            CategoryCardView(
                destination: HeartRateDetailScreen(viewModel: heartRateDetailViewModel),
                icon: "heart.fill",
                iconTint: Color(.systemRed),
                title: "Heart Rate"
            ) {
                Text("\(point.heartRate) bpm")
                    .font(.title2.bold())
            }
            .frame(maxWidth: .infinity)
        } else {
            placeholderCard(
                title: String(localized: "Heart Rate"),
                message: String(localized: "No synced data yet")
            )
        }
    }

    /// Pure entry point: the whole card pushes the Live Metrics screen,
    /// which starts the session on appear and stops it when dismissed.
    private var liveMetricsCard: some View {
        CategoryCardView(
            destination: LiveScreen(viewModel: liveViewModel),
            icon: "waveform",
            iconTint: Color(.systemTeal),
            title: "Live Metrics"
        ) {
            Text("Real-time metrics from your watch while the Live Metrics screen is open")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var sleepCard: some View {
        if let session = viewModel.myDayStats.sleep.session {
            CategoryCardView(
                destination: SleepDetailScreen(viewModel: sleepDetailViewModel),
                icon: "moon.fill",
                iconTint: Color(.systemIndigo),
                title: "Sleep"
            ) {
                VStack(alignment: .leading, spacing: 4) {
                    if let score = session.overallScore ?? viewModel.myDayStats.sleep.assessment?.overallScore {
                        Text("Score \(score)")
                            .font(.title2.bold())
                    }
                    Text(viewModel.stageSummary(for: session))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity)
        } else {
            placeholderCard(title: String(localized: "Sleep"), message: String(localized: "No synced data yet"))
        }
    }

    @ViewBuilder
    private var bodyBatteryCard: some View {
        if let level = viewModel.myDayStats.bodyBattery.currentLevel {
            CategoryCardView(
                destination: BodyBatteryDetailScreen(viewModel: bodyBatteryDetailViewModel),
                icon: BatterySymbolMapper.batterySymbol(for: level),
                iconTint: Color(.systemGreen),
                title: "Body Battery"
            ) {
                Text("\(level)")
                    .font(.title2.bold())
            }
            .frame(maxWidth: .infinity)
        } else {
            placeholderCard(
                title: String(localized: "Body Battery"),
                message: String(localized: "No synced data yet")
            )
        }
    }

    @ViewBuilder
    private var stressCard: some View {
        if let score = viewModel.myDayStats.stress.averageScore {
            CategoryCardView(
                destination: StressDetailScreen(viewModel: stressDetailViewModel),
                icon: "waveform.path",
                iconTint: Color(.systemOrange),
                title: "Stress"
            ) {
                Text("\(score) · \(StressCategoryMapper.label(for: score))")
                    .font(.title2.bold())
            }
            .frame(maxWidth: .infinity)
        } else {
            placeholderCard(title: String(localized: "Stress"), message: String(localized: "No synced data yet"))
        }
    }

    @ViewBuilder
    private var hrvCard: some View {
        if let summary = viewModel.myDayStats.hrv.summary, let lastNight = summary.lastNightAverage {
            CategoryCardView(
                destination: HrvDetailScreen(viewModel: hrvDetailViewModel),
                icon: "pulse",
                iconTint: Color(.systemPink),
                title: "HRV"
            ) {
                Text(
                    "\(Int(lastNight.rounded())) ms · \(HrvStatusMapper.shortStatus(lastNight: lastNight, summary: summary))"
                )
                .font(.title2.bold())
            }
            .frame(maxWidth: .infinity)
        } else {
            placeholderCard(title: String(localized: "HRV"), message: String(localized: "No synced data yet"))
        }
    }

    private func placeholderCard(title: String, message: String) -> some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.headline)
                Text(message)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
