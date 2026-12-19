//
//  ScanView.swift
//  GarminSyncIos
//
//  Created by buildmachine on 19/12/25.
//

import SwiftUI

@MainActor
struct ScanView: View {
    @ObservedObject var manager: GarminBLEManager

    var body: some View {
        Group {
            if manager.bluetoothState != .poweredOn {
                bluetoothOffContent
            } else if manager.discoveredDevices.isEmpty {
                emptyScanContent
            } else {
                deviceList
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(manager.isScanning ? "Stop" : "Scan") {
                    if manager.isScanning {
                        manager.stopScanning()
                    } else {
                        manager.startScanning()
                    }
                }
            }
        }
        .task {
            manager.startScanning()
        }
        .onChange(of: manager.bluetoothState) { _, newValue in
            if newValue == .poweredOn {
                manager.startScanning()
            }
        }
    }

    private var bluetoothOffContent: some View {
        ContentUnavailableView(
            "Bluetooth Off",
            systemImage: "bluetooth",
            description: Text("Turn on Bluetooth to scan for Garmin devices.")
        )
    }

    private var emptyScanContent: some View {
        ContentUnavailableView(
            manager.isScanning ? "Scanning for Devices" : "No Devices Found",
            systemImage: "figure.walk",
            description: Text(
                manager.isScanning
                    ? "Keep your Garmin watch nearby."
                    : "Tap Scan to look for Garmin watches."
            )
        )
    }

    private var deviceList: some View {
        List(manager.discoveredDevices, id: \.identifier) { device in
            Button {
                manager.connect(to: device)
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(device.name ?? "Unknown Device")
                            .font(.headline)
                        Text(device.identifier.uuidString)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(device.rssi) dBm")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
