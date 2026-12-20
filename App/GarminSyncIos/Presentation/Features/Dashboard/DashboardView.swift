import Foundation
import SwiftUI

@MainActor
struct DashboardView: View {
    @ObservedObject var viewModel: DashboardViewModel
    @ObservedObject var liveViewModel: LiveViewModel
    @Binding var selectedTab: AppTab

    var body: some View {
        Group {
            if viewModel.connectedDevice == nil {
                emptyState
            } else {
                dashboardList
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Sync") {
                    viewModel.sync()
                }
                .disabled(viewModel.connectionState != .connected || viewModel.isSyncBusy)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Disconnect", role: .destructive) {
                    viewModel.disconnect()
                }
            }
        }
        .alert("Connection Error", isPresented: errorBinding) {
            Button("OK") { viewModel.dismissError() }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
        .task {
            viewModel.loadHealthStats()
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "figure.run.circle")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("No Watch Connected")
                .font(.headline)
            Text("Connect a Garmin watch from the Scan tab to see your synced health data here.")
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

    private var dashboardList: some View {
        List {
            Section("Device") {
                Label(
                    viewModel.connectedDevice?.name ?? String(localized: "Unknown Device"),
                    systemImage: "figure.run.circle.fill"
                )
                Label(viewModel.connectedDevice?.id.uuidString ?? "—", systemImage: "number")
                Label(connectionStatus, systemImage: "antenna.radiowaves.left.and.right")
            }
            Section("Status") {
                statusRow(title: "Battery", value: batteryText, systemImage: batterySymbol)
                statusRow(title: "Last Sync", value: lastSyncText, systemImage: "clock")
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
            Section("Live Metrics") {
                if viewModel.isLiveMetricsActive {
                    NavigationLink("Open Live Metrics") {
                        LiveView(viewModel: liveViewModel)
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
            Section("Sync Pipeline") {
                pipelineStepper
                ProgressView(value: viewModel.pipelineProgress.overallFraction)
                Text(
                    String(
                        format: NSLocalizedString("%d%% complete", comment: ""),
                        Int(viewModel.pipelineProgress.overallFraction * 100)
                    )
                )
                .foregroundStyle(.secondary)
                statusRow(title: "Status", value: pipelineStatusText, systemImage: "arrow.triangle.2.circlepath")
                ForEach(Array(viewModel.discoveredFiles.enumerated()), id: \.offset) { _, file in
                    Label(file.name, systemImage: "doc")
                }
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

    private var pipelineStepper: some View {
        HStack(spacing: 8) {
            PipelineStepView(
                icon: "antenna.radiowaves.left.and.right",
                label: "Connect",
                state: stepState(for: 0)
            )
            PipelineStepView(
                icon: "arrow.down.circle",
                label: "Download",
                state: stepState(for: 1)
            )
            PipelineStepView(
                icon: "externaldrive",
                label: "Local",
                state: stepState(for: 2)
            )
            PipelineStepView(
                icon: "heart.fill",
                label: "Health",
                state: stepState(for: 3)
            )
        }
    }

    private func stepState(for index: Int) -> StepState {
        let currentStage = currentStepIndex
        if index < currentStage {
            return .completed
        } else if index == currentStage {
            return .active
        } else {
            return .pending
        }
    }

    private var currentStepIndex: Int {
        switch viewModel.pipelineProgress.stage {
        case .idle:
            return -1
        case .connecting:
            return 0
        case .requestingFiles, .downloadingFiles:
            return 1
        case .processingLocally:
            return 2
        case .exportingToHealthKit:
            return 3
        case .completed:
            return 4
        case .failed:
            return -1
        }
    }

    private enum StepState {
        case pending
        case active
        case completed
    }

    private struct PipelineStepView: View {
        let icon: String
        let label: String
        let state: StepState

        var body: some View {
            VStack(spacing: 4) {
                Image(systemName: iconName)
                    .foregroundStyle(iconColor)
                Text(label)
                    .font(.caption)
                    .foregroundStyle(textColor)
            }
            .frame(maxWidth: .infinity)
        }

        private var iconName: String {
            if state == .completed {
                return "checkmark.circle.fill"
            }
            return icon
        }

        private var iconColor: Color {
            switch state {
            case .completed:
                return .green
            case .active:
                return .accentColor
            case .pending:
                return .secondary
            }
        }

        private var textColor: Color {
            switch state {
            case .completed, .active:
                return .primary
            case .pending:
                return .secondary
            }
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.dismissError() } }
        )
    }

    private var connectionStatus: String {
        switch viewModel.connectionState {
        case .connected:
            return String(localized: "Connected")
        case .reconnecting:
            return String(localized: "Reconnecting…")
        case .connecting:
            return String(localized: "Connecting…")
        case .disconnected:
            return String(localized: "Disconnected")
        }
    }

    private var pipelineStatusText: String {
        switch viewModel.pipelineProgress.stage {
        case .idle:
            return String(localized: "Idle")
        case .connecting:
            return String(localized: "Connecting…")
        case .requestingFiles:
            return String(localized: "Requesting file list…")
        case .downloadingFiles(let total):
            return String(
                format: NSLocalizedString("Downloading files (%d total)…", comment: ""),
                total
            )
        case .processingLocally(let current, _):
            return String(
                format: NSLocalizedString("Processing %@ locally…", comment: ""),
                current
            )
        case .exportingToHealthKit(let current, _):
            return String(
                format: NSLocalizedString("Exporting %@ to HealthKit…", comment: ""),
                current
            )
        case .completed:
            return String(localized: "Sync completed")
        case .failed(let error):
            return String(
                format: NSLocalizedString("Failed: %@", comment: ""),
                error.localizedMessage
            )
        }
    }

    private var batteryText: String {
        guard let level = viewModel.batteryLevel else { return "—" }
        return String(format: NSLocalizedString("%d%%", comment: ""), level)
    }

    private var batterySymbol: String {
        guard let level = viewModel.batteryLevel else { return "battery.100" }
        switch level {
        case ..<25: return "battery.25"
        case ..<50: return "battery.50"
        case ..<75: return "battery.75"
        default: return "battery.100"
        }
    }

    private var lastSyncText: String {
        guard let date = viewModel.lastSyncDate else { return String(localized: "Never") }
        return formatDate(date)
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
