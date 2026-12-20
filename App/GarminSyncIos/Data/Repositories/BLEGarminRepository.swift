import BLEKit
import Combine
import CoreBluetooth
import Foundation
import GarminCore

@MainActor
final class BLEGarminRepository: GarminDeviceRepository {
    let bluetoothStateSubject = CurrentValueSubject<BluetoothState, Never>(.unknown)
    let connectionStateSubject = CurrentValueSubject<GarminConnectionState, Never>(.disconnected)
    let isScanningSubject = CurrentValueSubject<Bool, Never>(false)
    let discoveredDevicesSubject = CurrentValueSubject<[GarminDevice], Never>([])
    let connectedDeviceSubject = CurrentValueSubject<GarminDevice?, Never>(nil)
    let errorMessageSubject = CurrentValueSubject<String?, Never>(nil)

    var central: GarminBLECentral?
    var communicator: CommunicatorV2?
    var onGFIDPacket: (([UInt8]) -> Void)?

    init(createCentral: Bool = true) {
        if createCentral {
            central = GarminBLECentral(delegate: self, onGFDIPacket: { [weak self] packet in
                self?.onGFIDPacket?(packet)
            })
        }
    }

    var bluetoothState: AnyPublisher<BluetoothState, Never> {
        bluetoothStateSubject.eraseToAnyPublisher()
    }

    var connectionState: AnyPublisher<GarminConnectionState, Never> {
        connectionStateSubject.eraseToAnyPublisher()
    }

    var isScanning: AnyPublisher<Bool, Never> {
        isScanningSubject.eraseToAnyPublisher()
    }

    var discoveredDevices: AnyPublisher<[GarminDevice], Never> {
        discoveredDevicesSubject.eraseToAnyPublisher()
    }

    var connectedDevice: AnyPublisher<GarminDevice?, Never> {
        connectedDeviceSubject.eraseToAnyPublisher()
    }

    var errorMessage: AnyPublisher<String?, Never> {
        errorMessageSubject.eraseToAnyPublisher()
    }

    func startScanning() {
        guard bluetoothStateSubject.value == .poweredOn, connectedDeviceSubject.value == nil else { return }
        discoveredDevicesSubject.send([])
        central?.scan()
        isScanningSubject.send(true)
    }

    func stopScanning() {
        central?.stopScan()
        isScanningSubject.send(false)
    }

    func connect(to device: GarminDevice) {
        stopScanning()
        errorMessageSubject.send(nil)
        connectionStateSubject.send(.connecting)
        central?.connect(DiscoveredGarminDevice(identifier: device.id, name: device.name, rssi: device.rssi))
    }

    func disconnect() {
        guard let device = connectedDeviceSubject.value else {
            connectedDeviceSubject.send(nil)
            connectionStateSubject.send(.disconnected)
            communicator = nil
            return
        }
        central?.disconnect(DiscoveredGarminDevice(identifier: device.id, name: device.name, rssi: device.rssi))
    }

    static func bluetoothState(from state: CBManagerState) -> BluetoothState {
        switch state {
        case .unknown:
            return .unknown
        case .resetting:
            return .resetting
        case .unsupported:
            return .unsupported
        case .unauthorized:
            return .unauthorized
        case .poweredOff:
            return .poweredOff
        case .poweredOn:
            return .poweredOn
        @unknown default:
            return .unknown
        }
    }

    func adoptConnectedDevice(from central: GarminBLECentral) {
        guard connectedDeviceSubject.value == nil else { return }
        guard let device = central.connectedDevices().first else { return }
        central.stopScan()
        isScanningSubject.send(false)
        connectedDeviceSubject.send(GarminDevice(id: device.identifier, name: device.name, rssi: device.rssi))
        connectionStateSubject.send(.connecting)
        central.connect(device)
    }
}

extension BLEGarminRepository: @MainActor GarminBLECentralDelegate {
    func garminCentral(_ central: GarminBLECentral, didUpdateState state: CBManagerState) {
        bluetoothStateSubject.send(Self.bluetoothState(from: state))
        if state == .poweredOn {
            adoptConnectedDevice(from: central)
        } else {
            isScanningSubject.send(false)
            discoveredDevicesSubject.send([])
            connectedDeviceSubject.send(nil)
            connectionStateSubject.send(.disconnected)
            communicator = nil
        }
    }

    func garminCentral(_ central: GarminBLECentral, didDiscover device: DiscoveredGarminDevice) {
        var devices = discoveredDevicesSubject.value
        guard !devices.contains(where: { $0.id == device.identifier }) else { return }
        devices.append(GarminDevice(id: device.identifier, name: device.name, rssi: device.rssi))
        discoveredDevicesSubject.send(devices)
    }

    func garminCentral(_ central: GarminBLECentral, didConnect connection: GarminPeripheralConnection) {
        isScanningSubject.send(false)
        connectedDeviceSubject.send(GarminDevice(id: connection.identifier, name: connection.name))
        connectionStateSubject.send(.connected)
        errorMessageSubject.send(nil)
        communicator = connection.communicator
    }

    func garminCentral(
        _ central: GarminBLECentral,
        didDisconnect connection: GarminPeripheralConnection,
        willAttemptReconnect: Bool
    ) {
        if willAttemptReconnect {
            connectionStateSubject.send(.reconnecting)
        } else {
            connectedDeviceSubject.send(nil)
            connectionStateSubject.send(.disconnected)
            communicator = nil
        }
    }

    func garminCentral(
        _ central: GarminBLECentral,
        didFailToConnect device: DiscoveredGarminDevice,
        error: (any Error)?
    ) {
        connectionStateSubject.send(.disconnected)
        errorMessageSubject.send(
            error?.localizedDescription
                ?? String(
                    format: NSLocalizedString("Failed to connect to %@", comment: ""),
                    device.name ?? String(localized: "Unknown Device")
                )
        )
    }
}
