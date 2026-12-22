import Foundation
import GarminCore
import SwiftUI

#if DEBUG
@MainActor
struct DebugSettingsView: View {
    @ObservedObject var dashboardViewModel: DeviceViewModel
    let persistenceService: SyncPersistenceService?

    @AppStorage(DebugLogRecorder.enabledDefaultsKey) private var debugLoggingEnabled = false
    @State private var showsClearConfirmation = false
    @State private var feedbackMessage: String?

    var body: some View {
        Form {
            Section("Logging") {
                Toggle("Enable debug logging", isOn: $debugLoggingEnabled)
            }
            Section("Debug Data") {
                Button("Insert Example Data") {
                    insertExampleData()
                }
                .disabled(persistenceService?.registeredDeviceId == nil)
                .prominentGlassButtonStyle()
                if persistenceService?.registeredDeviceId == nil {
                    Text("Register or connect a device first")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button("Clear Store", role: .destructive) {
                    showsClearConfirmation = true
                }
                .prominentGlassButtonStyle()
                if let feedbackMessage {
                    Text(feedbackMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Debug")
        .onChange(of: debugLoggingEnabled) { _, newValue in
            DebugLogRecorder.shared.isEnabled = newValue
        }
        .confirmationDialog(
            "Delete all stored data? This cannot be undone.",
            isPresented: $showsClearConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete All Data", role: .destructive) {
                clearStore()
            }
        }
    }

    private func insertExampleData() {
        guard let persistenceService else { return }
        let inserted = persistenceService.insertExampleDataForRegisteredDevice()
        dashboardViewModel.loadHealthStats()
        feedbackMessage = inserted
            ? String(localized: "Example data inserted.")
            : String(localized: "No device is registered.")
    }

    private func clearStore() {
        guard let persistenceService else { return }
        do {
            try persistenceService.clearAllData()
            dashboardViewModel.loadHealthStats()
            feedbackMessage = String(localized: "Store cleared.")
        } catch {
            feedbackMessage = String(localized: "The store could not be cleared.")
        }
    }
}
#endif
