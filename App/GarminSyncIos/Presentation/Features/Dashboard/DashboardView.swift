import Foundation
import SwiftUI

@MainActor
struct DashboardView: View {
    @ObservedObject var viewModel: DashboardViewModel

    var body: some View {
        List {
            Section("Device") {
                Label(
                    viewModel.connectedDevice?.name ?? "Unknown Device",
                    systemImage: "figure.run.circle.fill"
                )
                Label(viewModel.connectedDevice?.id.uuidString ?? "—", systemImage: "number")
                Label(connectionStatus, systemImage: "antenna.radiowaves.left.and.right")
            }
            Section("Status") {
                statusRow(title: "Battery", value: batteryText, systemImage: batterySymbol)
                statusRow(title: "Last Sync", value: lastSyncText, systemImage: "clock")
            }
            Section("Sync") {
                statusRow(title: "Status", value: syncStatusText, systemImage: "arrow.triangle.2.circlepath")
                if let progress = viewModel.downloadProgress {
                    HStack {
                        Label(progress.fileName, systemImage: "arrow.down.circle")
                        Spacer()
                        Text(
                            "\(progress.bytesReceived) / \(progress.totalBytes) bytes "
                                + "(\(Int(progress.fraction * 100))%)"
                        )
                        .foregroundStyle(.secondary)
                    }
                    ProgressView(value: progress.fraction)
                }
                ForEach(Array(viewModel.discoveredFiles.enumerated()), id: \.offset) { _, file in
                    Label(file.name, systemImage: "doc")
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Sync") {
                    viewModel.sync()
                }
                .disabled(viewModel.connectionState != .connected || viewModel.isSyncBusy)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Disconnect", role: .destructive) {
                    viewModel.disconnect()
                }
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

    private var connectionStatus: String {
        switch viewModel.connectionState {
        case .connected:
            return "Connected"
        case .reconnecting:
            return "Reconnecting…"
        case .connecting:
            return "Connecting…"
        case .disconnected:
            return "Disconnected"
        }
    }

    private var syncStatusText: String {
        switch viewModel.syncState {
        case .idle:
            return "Idle"
        case .requestingFileList:
            return "Requesting file list…"
        case .fileListReceived(let count):
            return "Received \(count) file\(count == 1 ? "" : "s")"
        case .failed(let message):
            return "Failed: \(message)"
        }
    }

    private var batteryText: String {
        guard let level = viewModel.batteryLevel else { return "—" }
        return "\(level)%"
    }

    private var batterySymbol: String {
        guard let level = viewModel.batteryLevel else { return "battery.100" }
        switch level {
        case ..<25: return "battery.25"
        case ..<50: return "battery.50"
        case ..<75: return "battery.75"
        default: return "battery.100"
        }
    }

    private var lastSyncText: String {
        guard let date = viewModel.lastSyncDate else { return "Never" }
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    private func statusRow(title: String, value: String, systemImage: String) -> some View {
        HStack {
            Label(title, systemImage: systemImage)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
        }
    }
}
