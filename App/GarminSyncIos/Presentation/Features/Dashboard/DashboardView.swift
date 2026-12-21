import Foundation
import SwiftUI

@MainActor
struct DashboardView: View {
    @ObservedObject var viewModel: DeviceViewModel
    @ObservedObject var liveViewModel: LiveViewModel
    @Binding var selectedTab: AppTab

    var body: some View {
        Group {
            if viewModel.connectedDevice == nil {
                disconnectedCard
            } else {
                summaryContent
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Summary")
        .task {
            viewModel.loadHealthStats()
        }
    }

    private var summaryContent: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                liveMetricsCard
                heartRateCard
                DashboardChartsView(
                    heartRateHistory: viewModel.heartRateHistory,
                    dailyActivity: viewModel.dailyActivity
                )
            }
            .padding()
        }
    }

    private var liveMetricsCard: some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Live Metrics")
                        .font(.headline)
                    Spacer()
                    if viewModel.isLiveMetricsActive {
                        Button("Stop", role: .destructive) {
                            viewModel.stopLiveMetrics()
                        }
                        .buttonStyle(.bordered)
                    } else {
                        Button("Start") {
                            viewModel.startLiveMetrics()
                        }
                        .buttonStyle(.bordered)
                        .disabled(viewModel.connectionState != .connected)
                    }
                }
                if viewModel.isLiveMetricsActive {
                    ForEach(liveViewModel.metricRows, id: \.title) { row in
                        MetricCardView(
                            title: row.title,
                            value: row.value,
                            systemImage: row.systemImage,
                            tint: row.tint
                        )
                    }
                }
                NavigationLink {
                    LiveView(viewModel: liveViewModel)
                } label: {
                    HStack {
                        Text("Open Live Metrics")
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var heartRateCard: some View {
        if let point = viewModel.lastHeartRate {
            MetricCardView(
                title: String(localized: "Last Synced HR"),
                value: "\(point.heartRate) bpm",
                systemImage: "heart.fill",
                tint: .red,
                subtitle: "Sampled \(formatDate(point.timestamp))"
            )
        } else {
            placeholderCard(
                title: String(localized: "Heart Rate"),
                message: String(localized: "No synced data yet")
            )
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
                .buttonStyle(.borderedProminent)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}
