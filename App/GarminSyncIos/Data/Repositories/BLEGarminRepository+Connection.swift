import BLEKit
import CoreBluetooth
import GarminCore

extension BLEGarminRepository {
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
            resetSync()
            return
        }
        central?.disconnect(DiscoveredGarminDevice(identifier: device.id, name: device.name, rssi: device.rssi))
    }

    func attachCommunicator(_ communicator: CommunicatorV2) {
        self.communicator = communicator
        communicatorReady = false
        communicator.onGFDIReady = { [weak self] in
            Task { @MainActor in
                print("DEBUG: onGFDIReady fired")
                self?.communicatorReady = true
                self?.sendPendingFileListRequest()
            }
        }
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
            resetSync()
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
        if let communicator = connection.communicator {
            attachCommunicator(communicator)
        }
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
            resetSync()
        }
    }

    func garminCentral(
        _ central: GarminBLECentral,
        didFailToConnect device: DiscoveredGarminDevice,
        error: (any Error)?
    ) {
        connectionStateSubject.send(.disconnected)
        errorMessageSubject.send(
            error?.localizedDescription ?? "Failed to connect to \(device.name ?? "Unknown Device")"
        )
    }
}
