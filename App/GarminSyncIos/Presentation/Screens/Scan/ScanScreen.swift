import Foundation
import SwiftUI

@MainActor
struct ScanScreen: View {
    @ObservedObject var viewModel: ScanScreenViewModel
    @Environment(\.dismiss) private var dismiss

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
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Scan for Devices")
        .toolbar {
            if viewModel.hasLastKnownDevice && !viewModel.isScanning {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Reconnect") {
                        viewModel.reconnectToLastDevice()
                    }
                    .prominentGlassButtonStyle()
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
                .prominentGlassButtonStyle()
            }
        }
        .onChange(of: viewModel.connectedDevice) { _, device in
            if device != nil {
                dismiss()
            }
        }
        .onAppear {
            viewModel.appear()
        }
        .onDisappear {
            viewModel.disappear()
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
            systemImage: "antenna.radiowaves.left.and.right.circle",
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
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(viewModel.discoveredDevices, id: \.id) { device in
                    Button {
                        viewModel.connect(to: device)
                    } label: {
                        deviceCard(for: device)
                    }
                }
            }
            .padding()
        }
    }

    private func deviceCard(for device: GarminDevice) -> some View {
        CardSurface {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(device.name ?? String(localized: "Unknown Device"))
                        .font(.headline)
                    Text(device.id.uuidString)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                signalBadge(for: device.rssi)
            }
        }
    }

    private func signalBadge(for rssi: Int) -> some View {
        let tint = SignalStrengthMapper.tint(for: rssi)
        return Text(String(format: NSLocalizedString("%d dBm", comment: ""), rssi))
            .font(.caption.bold())
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(tint.opacity(0.15), in: Capsule())
    }
}
