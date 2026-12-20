import Foundation
import SwiftUI

@MainActor
struct ScanView: View {
    @ObservedObject var viewModel: ScanViewModel

    var body: some View {
        Group {
            if viewModel.bluetoothState != .poweredOn {
                bluetoothOffContent
            } else if viewModel.discoveredDevices.isEmpty {
                emptyScanContent
            } else {
                deviceList
            }
        }
        .toolbar {
            if viewModel.hasLastKnownDevice && !viewModel.isScanning {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Reconnect") {
                        viewModel.reconnectToLastDevice()
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(viewModel.isScanning ? "Stop" : "Scan") {
                    if viewModel.isScanning {
                        viewModel.stopScanning()
                    } else {
                        viewModel.startScanning()
                    }
                }
            }
        }
        .onChange(of: viewModel.bluetoothState) { _, newValue in
            if newValue == .poweredOn {
                viewModel.startScanning()
            }
        }
        .onChange(of: viewModel.connectedDevice) { _, device in
            if device == nil {
                viewModel.startScanning()
            }
        }
        .onDisappear {
            let wasScanning = viewModel.isScanning
            viewModel.stopScanning()
            if viewModel.connectedDevice == nil && wasScanning && viewModel.hasLastKnownDevice {
                viewModel.reconnectToLastDevice()
            }
        }
        .alert("Connection Error", isPresented: errorBinding) {
            Button("OK") { viewModel.dismissError() }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.dismissError() } }
        )
    }

    private var bluetoothOffContent: some View {
        ContentUnavailableView(
            "Bluetooth Off",
            systemImage: "bluetooth.circle",
            description: Text("Turn on Bluetooth to scan for Garmin devices.")
        )
    }

    private var emptyScanContent: some View {
        ContentUnavailableView(
            viewModel.isScanning ? "Scanning for Devices" : "No Devices Found",
            systemImage: "figure.walk",
            description: Text(
                viewModel.isScanning
                    ? "Keep your Garmin watch nearby."
                    : "Tap Scan to look for Garmin watches."
            )
        )
    }

    private var deviceList: some View {
        List(viewModel.discoveredDevices, id: \.id) { device in
            Button {
                viewModel.connect(to: device)
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(device.name ?? String(localized: "Unknown Device"))
                            .font(.headline)
                        Text(device.id.uuidString)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(String(format: NSLocalizedString("%d dBm", comment: ""), device.rssi))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
