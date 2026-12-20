import Foundation
import SwiftUI

@MainActor
struct SettingsView: View {
    @ObservedObject var dashboardViewModel: DashboardViewModel
    @ObservedObject var liveViewModel: LiveViewModel
    @ObservedObject var scanViewModel: ScanViewModel

    @AppStorage("autoConnect") private var autoConnect = true
    @AppStorage("syncOnConnect") private var syncOnConnect = true

    @State private var showsScan = false

    var body: some View {
        Form {
            Section("Device") {
                Label(
                    dashboardViewModel.connectedDevice?.name ?? String(localized: "Unknown Device"),
                    systemImage: "figure.run.circle.fill"
                )
                Label(
                    dashboardViewModel.connectedDevice?.id.uuidString ?? "—",
                    systemImage: "number"
                )
                Label(connectionStatus, systemImage: "antenna.radiowaves.left.and.right")
            }
            Section("Status") {
                statusRow(title: "Battery", value: batteryText, systemImage: batterySymbol)
                statusRow(title: "Last Sync", value: lastSyncText, systemImage: "clock")
            }
            Section("Sync") {
                Button("Sync") {
                    dashboardViewModel.sync()
                }
                .disabled(
                    dashboardViewModel.connectionState != .connected || dashboardViewModel.isSyncBusy
                )
                Button("Disconnect", role: .destructive) {
                    dashboardViewModel.disconnect()
                }
                pipelineStepper
                ProgressView(value: dashboardViewModel.pipelineProgress.overallFraction)
                Text(
                    String(
                        format: NSLocalizedString("%d%% complete", comment: ""),
                        Int(dashboardViewModel.pipelineProgress.overallFraction * 100)
                    )
                )
                .foregroundStyle(.secondary)
                statusRow(
                    title: "Status",
                    value: pipelineStatusText,
                    systemImage: "arrow.triangle.2.circlepath"
                )
                ForEach(Array(dashboardViewModel.discoveredFiles.enumerated()), id: \.offset) { _, file in
                    Label(file.name, systemImage: "doc")
                }
            }
            Section("Live Metrics") {
                if dashboardViewModel.isLiveMetricsActive {
                    NavigationLink("Open Live Metrics") {
                        LiveView(viewModel: liveViewModel)
                    }
                    Button("Stop Live Metrics", role: .destructive) {
                        dashboardViewModel.stopLiveMetrics()
                    }
                } else {
                    Button("Start Live Metrics") {
                        dashboardViewModel.startLiveMetrics()
                    }
                    .disabled(dashboardViewModel.connectionState != .connected)
                }
            }
            Section("Connection") {
                Toggle("Connect automatically", isOn: $autoConnect)
                Toggle("Sync when connected", isOn: $syncOnConnect)
            }
            Section("Change Device") {
                Button("Change Device") {
                    dashboardViewModel.disconnect()
                    showsScan = true
                }
            }
            Section("About") {
                HStack {
                    Text("Version")
                    Spacer()
                    Text(appVersion)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Settings")
        .navigationDestination(isPresented: $showsScan) {
            ScanView(viewModel: scanViewModel)
        }
        .alert("Connection Error", isPresented: errorBinding) {
            Button("OK") { dashboardViewModel.dismissError() }
        } message: {
            Text(dashboardViewModel.errorMessage ?? "")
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
        switch dashboardViewModel.pipelineProgress.stage {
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
            get: { dashboardViewModel.errorMessage != nil },
            set: { if !$0 { dashboardViewModel.dismissError() } }
        )
    }

    private var connectionStatus: String {
        switch dashboardViewModel.connectionState {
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
        switch dashboardViewModel.pipelineProgress.stage {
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
        guard let level = dashboardViewModel.batteryLevel else { return "—" }
        return String(format: NSLocalizedString("%d%%", comment: ""), level)
    }

    private var batterySymbol: String {
        guard let level = dashboardViewModel.batteryLevel else { return "battery.100" }
        switch level {
        case ..<25: return "battery.25"
        case ..<50: return "battery.50"
        case ..<75: return "battery.75"
        default: return "battery.100"
        }
    }

    private var lastSyncText: String {
        guard let date = dashboardViewModel.lastSyncDate else { return String(localized: "Never") }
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

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}
