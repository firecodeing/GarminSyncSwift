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
                    disconnectedCard
                } else {
                    summaryContent
                }
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Summary")
        .navigationBarTitleDisplayMode(.inline)
        .transparentNavigationBar()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Sync", systemImage: "arrow.triangle.2.circlepath") {
                    viewModel.sync()
                }
                .disabled(viewModel.connectionState != .connected || viewModel.isSyncBusy)
            }
        }
        .task {
            viewModel.loadHealthStats()
        }
    }

    /// Overview cards in the confirmed order: Activity, Heart Rate, Live Metrics.
    /// VStack (not LazyVStack) so the stack fills the scroll view's width and
    /// proposes that full width to every card child.
    private var summaryContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                activityCard
                heartRateCard
                liveMetricsCard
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

    private var activityCard: some View {
        CategoryCardView(
            destination: ActivityDetailView(dailyActivity: viewModel.dailyActivity),
            icon: "flame.fill",
            iconTint: Color(.systemOrange),
            title: "Activity",
            timestamp: viewModel.lastSyncDate.map { "Synced \(formatShortDate($0))" }
        ) {
            HStack(alignment: .center, spacing: 16) {
                if let total = latestActivityTotal {
                    metricColumns(for: total)
                }
                Spacer(minLength: 0)
                ActivityRingsView(
                    activeCalories: latestActivityTotal?.activeCalories,
                    moderateMinutes: latestActivityTotal?.moderateMinutes,
                    vigorousMinutes: latestActivityTotal?.vigorousMinutes
                )
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// Metric columns (steps, calories, floors climbed, distance) for a day,
    /// with colored small labels and large values.
    @ViewBuilder
    private func metricColumns(for total: DailyActivityTotal) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 24) {
                metricColumn(
                    label: "Steps",
                    value: total.steps.map { formatInteger($0) } ?? "—",
                    tint: Color(.systemBlue)
                )
                metricColumn(
                    label: "Calories",
                    value: total.calories.map { formatNumber($0) } ?? "—",
                    tint: Color(.systemOrange)
                )
            }
            HStack(alignment: .top, spacing: 24) {
                metricColumn(
                    label: "Floors climbed",
                    value: total.ascent.map { formatNumber($0) } ?? "—",
                    tint: Color(.systemGreen)
                )
                metricColumn(
                    label: "Distance",
                    value: total.distance.map { formatDistance($0) } ?? "—",
                    tint: Color(.systemPurple)
                )
            }
        }
    }

    private func metricColumn(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption)
                .foregroundStyle(tint)
            Text(value)
                .font(.title3.bold())
        }
    }

    @ViewBuilder
    private var heartRateCard: some View {
        if let point = viewModel.lastHeartRate {
            CategoryCardView(
                destination: HeartRateDetailView(heartRateHistory: viewModel.heartRateHistory),
                icon: "heart.fill",
                iconTint: Color(.systemRed),
                title: "Heart Rate",
                timestamp: "Sampled \(formatShortDate(point.timestamp))"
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
                .buttonStyle(.borderedProminent)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func formatShortDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, HH:mm"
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

    private func formatDistance(_ meters: Double) -> String {
        if meters >= 1000 {
            return "\(formatNumber(meters / 1000)) km"
        }
        return "\(formatInteger(Int(meters))) m"
    }
}
