import Foundation
import SwiftUI

@MainActor
struct DashboardView: View {
    @ObservedObject var viewModel: DeviceViewModel
    @ObservedObject var liveViewModel: LiveViewModel
    let accentColor: Color
    @Binding var selectedTab: AppTab

    var body: some View {
        ZStack(alignment: .top) {
            // Applied here (outermost) so the gradient extends under the
            // status bar and the transparent navigation bar.
            PageMeshGradient(accent: accentColor)
                .ignoresSafeArea()
            Group {
                if viewModel.connectedDevice == nil {
                    disconnectedContent
                } else {
                    summaryContent
                }
            }
        }
        .background(Color(.systemGroupedBackground))
        .transparentNavigationBar()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Sync", systemImage: "arrow.triangle.2.circlepath") {
                    viewModel.sync()
                }
                .disabled(viewModel.connectionState != .connected || viewModel.isSyncBusy)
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
                Text("Synced \(formatHeaderDate(lastSyncDate))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Overview cards in the My Day order: Activity, Heart Rate, Live
    /// Metrics, then Sleep, Body Battery, Stress and HRV. VStack (not
    /// LazyVStack) so the stack fills the scroll view's width and proposes
    /// that full width to every card child.
    private var summaryContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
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

    private var disconnectedContent: some View {
        ScrollView {
            VStack(spacing: 16) {
                header
                disconnectedCard
            }
            .padding()
        }
        .scrollContentBackground(.hidden)
    }

    /// The most recent day that has any synced activity data.
    private var latestActivityTotal: DailyActivityTotal? {
        viewModel.dailyActivity.last { total in
            total.steps != nil || total.calories != nil || total.activeCalories != nil
                || total.distance != nil || total.ascent != nil
        }
    }

    /// The Activity card (D10): ONLY steps and active calories for the
    /// latest day. The rings, total calories, floors climbed and distance
    /// remain visible only on the Activity detail screen.
    private var activityCard: some View {
        CategoryCardView(
            destination: ActivityDetailView(
                dailyActivity: viewModel.dailyActivity,
                lastSyncDate: viewModel.myDayStats.lastSyncDate,
                loadSeries: viewModel.loadGraphSeries
            ),
            icon: "flame.fill",
            iconTint: Color(.systemOrange),
            title: "Activity"
        ) {
            if let total = latestActivityTotal {
                HStack(alignment: .top, spacing: 24) {
                    metricColumn(
                        label: "Steps",
                        value: total.steps.map { formatInteger($0) } ?? "—"
                    )
                    metricColumn(
                        label: "Active Cal",
                        value: total.activeCalories.map { formatNumber($0) } ?? "—"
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
                destination: HeartRateDetailView(
                    sampleDate: point.timestamp,
                    loadSeries: viewModel.loadGraphSeries
                ),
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
            destination: LiveView(viewModel: liveViewModel),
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
                destination: SleepDetailView(
                    loadSeries: viewModel.loadGraphSeries
                ),
                icon: "moon.fill",
                iconTint: Color(.systemIndigo),
                title: "Sleep"
            ) {
                VStack(alignment: .leading, spacing: 4) {
                    if let score = session.overallScore ?? viewModel.myDayStats.sleep.assessment?.overallScore {
                        Text("Score \(score)")
                            .font(.title2.bold())
                    }
                    Text(stageSummary(for: session))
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
                destination: BodyBatteryDetailView(
                    stats: viewModel.myDayStats.bodyBattery,
                    loadSeries: viewModel.loadGraphSeries
                ),
                icon: batterySymbol(for: level),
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
                destination: StressDetailView(
                    stats: viewModel.myDayStats.stress,
                    loadSeries: viewModel.loadGraphSeries
                ),
                icon: "waveform.path",
                iconTint: Color(.systemOrange),
                title: "Stress"
            ) {
                Text("\(score) · \(stressCategory(for: score))")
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
                destination: HrvDetailView(
                    stats: viewModel.myDayStats.hrv,
                    loadSeries: viewModel.loadGraphSeries
                ),
                icon: "pulse",
                iconTint: Color(.systemPink),
                title: "HRV"
            ) {
                Text("\(Int(lastNight.rounded())) ms · \(hrvStatus(lastNight: lastNight, summary: summary))")
                    .font(.title2.bold())
            }
            .frame(maxWidth: .infinity)
        } else {
            placeholderCard(title: String(localized: "HRV"), message: String(localized: "No synced data yet"))
        }
    }

    /// "deep 1h12m · light 4h05m · rem 1h38m" for the sleep card.
    private func stageSummary(for session: MyDayStatsSnapshot.SleepSession) -> String {
        [
            "deep \(formatDuration(session.deepDuration))",
            "light \(formatDuration(session.lightDuration))",
            "rem \(formatDuration(session.remDuration))",
        ]
        .joined(separator: " · ")
    }

    /// Garmin stress ranges: Rest 0-25, Low 26-50, Medium 51-75, High 76-100.
    private func stressCategory(for score: Int) -> String {
        switch score {
        case ...25:
            return String(localized: "rest")
        case 26...50:
            return String(localized: "low")
        case 51...75:
            return String(localized: "medium")
        default:
            return String(localized: "high")
        }
    }

    /// HRV status against the persisted baseline range.
    private func hrvStatus(lastNight: Double, summary: MyDayStatsSnapshot.HrvSummary) -> String {
        guard let lower = summary.baselineBalancedLower, let upper = summary.baselineBalancedUpper else {
            return String(localized: "no baseline")
        }
        if lastNight < lower {
            return String(localized: "low")
        }
        if lastNight > upper {
            return String(localized: "high")
        }
        return String(localized: "balanced")
    }

    private func batterySymbol(for level: Int) -> String {
        switch level {
        case ..<25: return "battery.25"
        case ..<50: return "battery.50"
        case ..<75: return "battery.75"
        default: return "battery.100"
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

    private var disconnectedCard: some View {
        CardSurface {
            VStack(spacing: 16) {
                Image(systemName: "figure.run.circle")
                    .font(.system(size: 48))
                    .foregroundStyle(.secondary)
                Text("Watch Not Connected")
                    .font(.headline)
                Text("Open Settings to reconnect your watch or sync your data.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                Button("Open Settings") {
                    selectedTab = .settings
                }
                .prominentGlassButtonStyle()
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// Compact duration, e.g. "1h12m" or "24m".
    private func formatDuration(_ interval: TimeInterval) -> String {
        let totalMinutes = Int((interval / 60).rounded())
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return String(format: "%dh%02dm", hours, minutes)
        }
        return "\(minutes)m"
    }

    /// Header subtitle date, e.g. "Mar 4".
    private func formatHeaderDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date)
    }

    private func formatInteger(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    private func formatNumber(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 1
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }
}
