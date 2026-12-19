//
//  GarminBLEManager.swift
//  GarminSyncIos
//
//  Created by buildmachine on 19/12/25.
//

import BLEKit
import Combine
import CoreBluetooth
import Foundation

@MainActor
final class GarminBLEManager: ObservableObject {
    enum ConnectionState: Equatable {
        case disconnected
        case connecting
        case connected
        case reconnecting
    }

    @Published var bluetoothState: CBManagerState = .unknown
    @Published var connectionState: ConnectionState = .disconnected
    @Published var isScanning = false
    @Published var discoveredDevices: [DiscoveredGarminDevice] = []
    @Published var connectedDevice: DiscoveredGarminDevice?
    @Published var errorMessage: String?

    private var central: GarminBLECentral?

    func start() {
        guard central == nil else { return }
        central = GarminBLECentral(delegate: self, onGFDIPacket: { _ in })
    }

    func startScanning() {
        guard bluetoothState == .poweredOn, connectedDevice == nil else { return }
        discoveredDevices = []
        central?.scan()
        isScanning = true
    }

    func stopScanning() {
        central?.stopScan()
        isScanning = false
    }

    func connect(to device: DiscoveredGarminDevice) {
        stopScanning()
        errorMessage = nil
        connectionState = .connecting
        central?.connect(device)
    }

    func disconnect() {
        if let device = connectedDevice {
            central?.disconnect(device)
        }
        connectedDevice = nil
        connectionState = .disconnected
    }
}

extension GarminBLEManager: @MainActor GarminBLECentralDelegate {
    func garminCentral(_ central: GarminBLECentral, didUpdateState state: CBManagerState) {
        bluetoothState = state
        if state == .poweredOn {
            adoptConnectedDevice(from: central)
        } else {
            isScanning = false
            discoveredDevices = []
            connectedDevice = nil
            connectionState = .disconnected
        }
    }

    private func adoptConnectedDevice(from central: GarminBLECentral) {
        guard connectedDevice == nil else { return }
        guard let device = central.connectedDevices().first else { return }
        central.stopScan()
        isScanning = false
        connectedDevice = device
        connectionState = .connecting
        central.connect(device)
    }

    func garminCentral(_ central: GarminBLECentral, didDiscover device: DiscoveredGarminDevice) {
        guard !discoveredDevices.contains(where: { $0.identifier == device.identifier }) else { return }
        discoveredDevices.append(device)
    }

    func garminCentral(_ central: GarminBLECentral, didConnect connection: GarminPeripheralConnection) {
        isScanning = false
        connectedDevice = DiscoveredGarminDevice(identifier: connection.identifier, name: connection.name)
        connectionState = .connected
    }

    func garminCentral(
        _ central: GarminBLECentral,
        didDisconnect connection: GarminPeripheralConnection,
        willAttemptReconnect: Bool
    ) {
        if willAttemptReconnect {
            connectionState = .reconnecting
        } else {
            connectedDevice = nil
            connectionState = .disconnected
        }
    }

    func garminCentral(
        _ central: GarminBLECentral,
        didFailToConnect device: DiscoveredGarminDevice,
        error: (any Error)?
    ) {
        connectionState = .disconnected
        errorMessage = error?.localizedDescription ?? "Failed to connect to \(device.name ?? "Unknown Device")"
    }
}
