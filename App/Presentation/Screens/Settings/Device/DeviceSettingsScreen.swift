import Foundation
import SwiftUI

@MainActor
struct DeviceSettingsScreen: View {
    @ObservedObject var viewModel: DeviceSettingsScreenViewModel
    @ObservedObject var scanViewModel: ScanScreenViewModel
    @State private var isChangeDeviceSheetPresented = false

    var body: some View {
        Form {
            Section("Device") {
                deviceCard
            }
            if !viewModel.batteryHistory.isEmpty {
                Section("Battery History") {
                    BatteryHistoryChart(samples: viewModel.batteryHistory)
                        .frame(height: 160)
                }
            }
            Section {
                if viewModel.connectedDevice == nil {
                    NavigationLink {
                        ScanScreen(viewModel: scanViewModel)
                    } label: {
                        Text("Scan for Devices")
                            .frame(maxWidth: .infinity)
                    }
                    .prominentGlassButtonStyle()
                } else {
                    Button {
                        viewModel.disconnect()
                        isChangeDeviceSheetPresented = true
                    } label: {
                        Text("Change Device")
                            .frame(maxWidth: .infinity)
                    }
                    .prominentGlassButtonStyle()
                }
            }
            if hasKnownDevice {
                Section {
                    if viewModel.connectedDevice != nil {
                        Button("Disconnect", role: .destructive) {
                            viewModel.disconnect()
                        }
                        .prominentGlassButtonStyle()
                    } else {
                        Button("Connect") {
                            scanViewModel.reconnectToLastDevice()
                        }
                        .prominentGlassButtonStyle()
                    }
                    Button("Forget Device", role: .destructive) {
                        viewModel.forgetDevice()
                    }
                }
            }
        }
        .navigationTitle("Device")
        .sheet(isPresented: $isChangeDeviceSheetPresented) {
            ScanScreen(viewModel: scanViewModel)
        }
    }

    /// Whether any device is known: connected right now or remembered from
    /// a previous connection. Gates the connection-action section so it
    /// never renders empty.
    private var hasKnownDevice: Bool {
        viewModel.connectedDevice != nil || scanViewModel.hasLastKnownDevice
    }

    private var deviceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "figure.run.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.deviceName)
                        .font(.headline)
                    Text(viewModel.deviceUUID)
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
                Text(viewModel.batteryText)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var statusBadge: some View {
        Text(viewModel.connectionStatus)
            .font(.caption.bold())
            .foregroundStyle(statusColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(statusColor.opacity(0.15), in: Capsule())
    }

    private var statusColor: Color {
        ConnectionStateMapper.badgeColor(for: viewModel.connectionState)
    }

    private var batterySymbol: String {
        guard let level = viewModel.batteryLevel else { return "battery.100" }
        return BatterySymbolMapper.batterySymbol(for: level)
    }
}
