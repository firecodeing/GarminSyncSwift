import Foundation
import SwiftUI

@MainActor
struct SyncSettingsView: View {
    @ObservedObject var dashboardViewModel: DeviceViewModel
    let legacySyncFlushSetting: LegacySyncFlushSettingUseCaseProtocol
    @State private var legacySyncFlushEnabled: Bool

    init(
        dashboardViewModel: DeviceViewModel,
        legacySyncFlushSetting: LegacySyncFlushSettingUseCaseProtocol
    ) {
        _dashboardViewModel = ObservedObject(wrappedValue: dashboardViewModel)
        self.legacySyncFlushSetting = legacySyncFlushSetting
        _legacySyncFlushEnabled = State(wrappedValue: legacySyncFlushSetting.isEnabled)
    }

    var body: some View {
        Form {
            Section {
                statusRow(title: "Last Sync", value: lastSyncText, systemImage: "clock")
            }
            Section("Sync") {
                HStack {
                    Button("Sync") {
                        dashboardViewModel.sync()
                    }
                    .disabled(
                        dashboardViewModel.connectionState != .connected || dashboardViewModel.isSyncBusy
                    )
                    Button("Stop") {
                        dashboardViewModel.stopSync()
                    }
                    .disabled(!dashboardViewModel.isSyncBusy)
                }
                .disabled(
                    dashboardViewModel.connectionState != .connected || dashboardViewModel.isSyncBusy
                )
                .prominentGlassButtonStyle()
                Toggle("Legacy sync flush", isOn: legacySyncFlushBinding)
                Button("Mark All as Not Synced") {
                    dashboardViewModel.resetSyncedFlags()
                }
                .disabled(
                    dashboardViewModel.connectionState != .connected || dashboardViewModel.isSyncBusy
                )
                .prominentGlassButtonStyle()
                syncCard
                ForEach(Array(dashboardViewModel.discoveredFiles.enumerated()), id: \.offset) { _, file in
                    Label(file.name, systemImage: "doc")
                }
            }
        }
        .navigationTitle("Sync")
    }

    /// The legacy sync flush toggle (B4): writes through to the settings use
    /// case, which persists the value the sync service reads at sync start.
    private var legacySyncFlushBinding: Binding<Bool> {
        Binding(
            get: { legacySyncFlushEnabled },
            set: {
                legacySyncFlushEnabled = $0
                legacySyncFlushSetting.setEnabled($0)
            }
        )
    }

    private var syncCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            pipelineStepper
            ProgressView(value: dashboardViewModel.pipelineProgress.overallFraction)
                .tint(Color.accentColor)
            Text(
                String(
                    format: NSLocalizedString("%d%% complete", comment: ""),
                    Int(dashboardViewModel.pipelineProgress.overallFraction * 100)
                )
            )
            .foregroundStyle(.secondary)
            tintedStatusRow(
                title: "Status",
                value: pipelineStatusText,
                systemImage: "arrow.triangle.2.circlepath"
            )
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
                    .font(.title3)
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

    private func tintedStatusRow(
        title: LocalizedStringKey,
        value: String,
        systemImage: String
    ) -> some View {
        HStack {
            Image(systemName: systemImage)
                .foregroundStyle(Color.accentColor)
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
        }
    }
}
