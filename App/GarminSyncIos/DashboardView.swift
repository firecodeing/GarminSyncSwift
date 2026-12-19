//
//  DashboardView.swift
//  GarminSyncIos
//
//  Created by buildmachine on 19/12/25.
//

import SwiftUI

@MainActor
struct DashboardView: View {
    @ObservedObject var manager: GarminBLEManager

    var body: some View {
        List {
            Section("Device") {
                Label(
                    manager.connectedDevice?.name ?? "Unknown Device",
                    systemImage: "figure.run.circle.fill"
                )
                Label(manager.connectedDevice?.identifier.uuidString ?? "—", systemImage: "number")
                Label(connectionStatus, systemImage: "antenna.radiowaves.left.and.right")
            }
            Section("Status") {
                statusRow(title: "Battery", value: "—", systemImage: "battery.100")
                statusRow(title: "Sync Status", value: "Not synced", systemImage: "arrow.triangle.2.circlepath")
                statusRow(title: "Last Sync", value: "Never", systemImage: "clock")
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Disconnect", role: .destructive) {
                    manager.disconnect()
                }
            }
        }
    }

    private var connectionStatus: String {
        switch manager.connectionState {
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

    private func statusRow(title: String, value: String, systemImage: String) -> some View {
        HStack {
            Label(title, systemImage: systemImage)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
        }
    }
}
