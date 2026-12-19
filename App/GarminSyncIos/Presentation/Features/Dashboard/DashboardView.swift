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
                statusRow(title: "Battery", value: "—", systemImage: "battery.100")
                statusRow(title: "Last Sync", value: "Never", systemImage: "clock")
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

    private func statusRow(title: String, value: String, systemImage: String) -> some View {
        HStack {
            Label(title, systemImage: systemImage)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
        }
    }
}
