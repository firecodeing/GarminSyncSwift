import Foundation
import SwiftUI

@MainActor
struct DashboardView: View {
    @ObservedObject var viewModel: DashboardViewModel
    @ObservedObject var liveViewModel: LiveViewModel
    var isDeviceRegistered: Bool
    @Binding var selectedTab: AppTab

    var body: some View {
        Group {
            if !isDeviceRegistered {
                setupEmptyState
            } else if viewModel.connectedDevice == nil {
                disconnectedEmptyState
            } else {
                dashboardList
            }
        }
        .task {
            viewModel.loadHealthStats()
        }
    }

    private var setupEmptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "figure.run.circle")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("Set Up Your Watch")
                .font(.headline)
            Text("Scan for a Garmin watch to sync your health data here.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button("Scan for Devices") {
                selectedTab = .scan
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var disconnectedEmptyState: some View {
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
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var dashboardList: some View {
        List {
            Section("Live Metrics") {
                if viewModel.isLiveMetricsActive {
                    ForEach(liveViewModel.metricRows, id: \.title) { row in
                        HStack {
                            Label(row.title, systemImage: row.systemImage)
                            Spacer()
                            Text(row.value)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Button("Stop Live Metrics", role: .destructive) {
                        viewModel.stopLiveMetrics()
                    }
                } else {
                    Button("Start Live Metrics") {
                        viewModel.startLiveMetrics()
                    }
                    .disabled(viewModel.connectionState != .connected)
                }
            }
            Section("Heart Rate") {
                heartRateSection
            }
            Section("Trends") {
                DashboardChartsView(
                    heartRateHistory: viewModel.heartRateHistory,
                    dailyActivity: viewModel.dailyActivity
                )
            }
        }
    }

    @ViewBuilder
    private var heartRateSection: some View {
        if let point = viewModel.lastHeartRate {
            statusRow(
                title: "Last Synced HR",
                value: "\(point.heartRate) bpm",
                systemImage: "heart.fill"
            )
            Text("Sampled \(formatDate(point.timestamp))")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else {
            Text("No synced data yet")
                .foregroundStyle(.secondary)
        }
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    private func statusRow(title: LocalizedStringKey, value: String, systemImage: String) -> some View {
        HStack {
            Label(title, systemImage: systemImage)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
        }
    }
}
