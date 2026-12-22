import Foundation
import GarminCore
import SwiftUI

#if DEBUG
@MainActor
struct DebugSettingsScreen: View {
    @ObservedObject var viewModel: DebugSettingsScreenViewModel

    @State private var showsClearConfirmation = false

    var body: some View {
        Form {
            Section("Logging") {
                Toggle("Enable debug logging", isOn: $viewModel.debugLoggingEnabled)
            }
            Section("Privacy") {
                Toggle("Send device info reply", isOn: $viewModel.deviceInfoReplyEnabled)
                Text("Sends generic (anonymized) device identity to the watch.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Debug Data") {
                Button("Insert Example Data") {
                    Task { await viewModel.insertExampleData() }
                }
                .disabled(!viewModel.canInsertExampleData)
                .prominentGlassButtonStyle()
                if !viewModel.canInsertExampleData {
                    Text("Register or connect a device first")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button("Clear Store", role: .destructive) {
                    showsClearConfirmation = true
                }
                .prominentGlassButtonStyle()
                if let feedbackMessage = viewModel.feedbackMessage {
                    Text(feedbackMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Debug")
        .confirmationDialog(
            "Delete all stored data? This cannot be undone.",
            isPresented: $showsClearConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete All Data", role: .destructive) {
                Task { await viewModel.clearStore() }
            }
        }
    }
}
#endif
