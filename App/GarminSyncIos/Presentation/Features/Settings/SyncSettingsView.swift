import Foundation
import SwiftUI

@MainActor
struct SyncSettingsView: View {
    @ObservedObject var dashboardViewModel: DashboardViewModel
    @ObservedObject var liveViewModel: LiveViewModel

    var body: some View {
        Form {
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
            Section("Status") {
                statusRow(title: "Last Sync", value: lastSyncText, systemImage: "clock")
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
        }
        .navigationTitle("Sync")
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
}
