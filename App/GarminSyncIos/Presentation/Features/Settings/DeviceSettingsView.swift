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
                deviceCard
            }
            Section {
                if dashboardViewModel.connectedDevice == nil {
                    Button("Scan for Devices") {
                        showsScan = true
                    }
                    .prominentGlassButtonStyle()
                } else {
                    Button("Change Device") {
                        dashboardViewModel.disconnect()
                        showsScan = true
                    }
                    .prominentGlassButtonStyle()
                }
                Button("Disconnect", role: .destructive) {
                    dashboardViewModel.disconnect()
                }
                .prominentGlassButtonStyle()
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

    private var deviceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "figure.run.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(deviceName)
                        .font(.headline)
                    Text(deviceUUID)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                statusBadge
            }
            HStack(spacing: 8) {
                Image(systemName: batterySymbol)
                    .foregroundStyle(Color.accentColor)
                Text("Battery")
                Spacer()
                Text(batteryText)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var deviceName: String {
        dashboardViewModel.connectedDevice?.name ?? String(localized: "Unknown Device")
    }

    private var deviceUUID: String {
        dashboardViewModel.connectedDevice?.id.uuidString ?? "—"
    }

    private var statusBadge: some View {
        Text(connectionStatus)
            .font(.caption.bold())
            .foregroundStyle(statusColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(statusColor.opacity(0.15), in: Capsule())
    }

    private var statusColor: Color {
        switch dashboardViewModel.connectionState {
        case .connected:
            return .green
        case .connecting, .reconnecting:
            return .orange
        case .disconnected:
            return .gray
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
}
