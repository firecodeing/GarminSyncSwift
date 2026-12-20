import Foundation
import SwiftUI

@MainActor
struct DeviceSettingsView: View {
    @ObservedObject var dashboardViewModel: DeviceViewModel
    @ObservedObject var scanViewModel: ScanViewModel
    @ObservedObject var registrationViewModel: DeviceRegistrationViewModel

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
            }
            Section {
                Button("Disconnect", role: .destructive) {
                    dashboardViewModel.disconnect()
                }
                Button("Change Device") {
                    dashboardViewModel.disconnect()
                    showsScan = true
                }
                Button("Forget Device", role: .destructive) {
                    dashboardViewModel.disconnect()
                    registrationViewModel.forgetDevice()
                }
            }
        }
        .navigationTitle("Device")
        .navigationDestination(isPresented: $showsScan) {
            ScanView(viewModel: scanViewModel)
        }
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

    private func statusRow(title: LocalizedStringKey, value: String, systemImage: String) -> some View {
        HStack {
            Label(title, systemImage: systemImage)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
        }
    }
}
