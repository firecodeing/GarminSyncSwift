import Foundation
import SwiftUI

@MainActor
struct SyncSettingsScreen: View {
    @ObservedObject var viewModel: SyncSettingsScreenViewModel

    var body: some View {
        Form {
            Section {
                statusRow(title: "Last Sync", value: viewModel.lastSyncText, systemImage: "clock")
            }
            Section("Sync") {
                HStack {
                    Button("Sync") {
                        viewModel.sync()
                    }
                    .disabled(viewModel.syncDisabled)
                    Button("Stop") {
                        viewModel.stopSync()
                    }
                    .disabled(viewModel.stopDisabled)
                }
                .prominentGlassButtonStyle()
                Button("Mark All as Not Synced") {
                    viewModel.resetSyncedFlags()
                }
                .disabled(viewModel.syncDisabled)
                .prominentGlassButtonStyle()
                if let resetProgressText = viewModel.resetProgressText {
                    HStack {
                        Text(resetProgressText)
                        Spacer()
                        ProgressView()
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
                syncCard
                ForEach(Array(viewModel.discoveredFiles.enumerated()), id: \.offset) { _, file in
                    Label(file.type.localizedDisplayName, systemImage: "doc")
                }
            }
        }
        .navigationTitle("Sync")
    }

    private var syncCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            pipelineStepper
            ProgressView(value: viewModel.pipelineProgress.overallFraction)
                .tint(Color.accentColor)
            Text(
                String(
                    format: NSLocalizedString("%d%% complete", comment: ""),
                    Int(viewModel.pipelineProgress.overallFraction * 100)
                )
            )
            .foregroundStyle(.secondary)
            tintedStatusRow(
                title: "Status",
                value: viewModel.pipelineStatusText,
                systemImage: "arrow.triangle.2.circlepath"
            )
        }
    }

    private var pipelineStepper: some View {
        HStack(spacing: 8) {
            PipelineStepView(
                icon: "antenna.radiowaves.left.and.right",
                label: "Connect",
                state: viewModel.stepState(for: 0)
            )
            PipelineStepView(
                icon: "arrow.down.circle",
                label: "Download",
                state: viewModel.stepState(for: 1)
            )
            PipelineStepView(
                icon: "externaldrive",
                label: "Local",
                state: viewModel.stepState(for: 2)
            )
            PipelineStepView(
                icon: "heart.fill",
                label: "Health",
                state: viewModel.stepState(for: 3)
            )
        }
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
