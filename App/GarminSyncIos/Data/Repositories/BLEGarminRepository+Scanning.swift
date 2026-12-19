import BLEKit
import CoreBluetooth
import GarminCore

extension BLEGarminRepository {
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
