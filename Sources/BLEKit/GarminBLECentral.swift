/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift port for garmin_sync_ios.

 This file is part of Gadgetbridge, ported under the terms of the
 GNU Affero General Public License as published by the Free Software
 Foundation, either version 3 of the License, or (at your option) any
 later version.

 This program is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU Affero General Public License for more details.

 You should have received a copy of the GNU Affero General Public License
 along with this program.  If not, see <https://www.gnu.org/licenses/>. */

#if canImport(CoreBluetooth)
@preconcurrency import CoreBluetooth
import GarminCore

@MainActor
public final class GarminBLECentral: NSObject {
    public weak var delegate: GarminBLECentralDelegate?
    private let central: CBCentralManager
    private let onGFDIPacket: ([UInt8]) -> Void
    private var connections: [UUID: GarminPeripheralConnection] = [:]
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var connecting: Set<UUID> = []
    private var intentionalDisconnects: Set<UUID> = []
    private var desiredConnections: Set<UUID> = []
    private var pendingIdentifierConnects: Set<UUID> = []
    private var restoredPeripherals: [CBPeripheral] = []
    private var reconnectPolicy = ReconnectPolicy()
    private var reconnectTask: Task<Void, Never>?

    public init(
        restoreIdentifier: String? = nil,
        delegate: GarminBLECentralDelegate? = nil,
        onGFDIPacket: @escaping ([UInt8]) -> Void
    ) {
        self.delegate = delegate
        self.onGFDIPacket = onGFDIPacket
        var options: [String: Any] = [:]
        if let restoreIdentifier {
            options[CBCentralManagerOptionRestoreIdentifierKey] = restoreIdentifier
        }
        central = CBCentralManager(delegate: nil, queue: .main, options: options)
        super.init()
        central.delegate = self
    }

    public var state: CBManagerState {
        central.state
    }

    public func scan() {
        guard central.state == .poweredOn else { return }
        central.scanForPeripherals(withServices: [CBUUIDBridge.cbUUID(GarminML.service)])
    }

    public func stopScan() {
        guard central.state == .poweredOn else { return }
        central.stopScan()
    }

    public func connectedDevices() -> [DiscoveredGarminDevice] {
        guard central.state == .poweredOn else { return [] }
        return central.retrieveConnectedPeripherals(withServices: [CBUUIDBridge.cbUUID(GarminML.service)]).map {
            DiscoveredGarminDevice(peripheral: $0, rssi: 0)
        }
    }

    public func connect(_ device: DiscoveredGarminDevice) {
        connect(withIdentifier: device.identifier)
    }

    public func connect(withIdentifier identifier: UUID) {
        guard central.state == .poweredOn else { return }
        desiredConnections.insert(identifier)
        let service = CBUUIDBridge.cbUUID(GarminML.service)
        let connected = central.retrieveConnectedPeripherals(withServices: [service])
        let peripheral = connected.first { $0.identifier == identifier }
            ?? central.retrievePeripherals(withIdentifiers: [identifier]).first
        if let peripheral {
            attach(peripheral)
        } else {
            pendingIdentifierConnects.insert(identifier)
            scan()
        }
    }

    public func disconnect(_ device: DiscoveredGarminDevice) {
        disconnect(withIdentifier: device.identifier)
    }

    public func disconnect(withIdentifier identifier: UUID) {
        desiredConnections.remove(identifier)
        pendingIdentifierConnects.remove(identifier)
        guard let peripheral = connections[identifier]?.peripheral else { return }
        intentionalDisconnects.insert(identifier)
        central.cancelPeripheralConnection(peripheral)
    }

    private func attach(_ peripheral: CBPeripheral) {
        let identifier = peripheral.identifier
        guard connections[identifier] == nil, !connecting.contains(identifier) else { return }
        peripherals[identifier] = peripheral
        if peripheral.state == .connected {
            // Already connected at the OS level: didConnect will not fire
            // again, so set up the connection directly.
            startConnection(for: peripheral)
            return
        }
        connecting.insert(identifier)
        central.connect(peripheral)
    }

    private func startConnection(for peripheral: CBPeripheral) {
        reconnectPolicy.reset()
        central.stopScan()
        let connection = GarminPeripheralConnection(
            peripheral: peripheral,
            onGFDIPacket: onGFDIPacket,
            onReady: { [weak self] ready in
                guard let self else { return }
                self.connections[ready.identifier] = ready
                self.delegate?.garminCentral(self, didConnect: ready)
            }
        )
        connections[peripheral.identifier] = connection
        connection.start()
    }

    private func scheduleReconnect(to peripheral: CBPeripheral) {
        let delay = reconnectPolicy.nextDelay()
        reconnectTask?.cancel()
        reconnectTask = Task { [weak self] in
            if delay > 0 {
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
            guard let self, !Task.isCancelled else { return }
            self.attach(peripheral)
        }
    }

    private func isUnhealthyDisconnect(_ error: Error?) -> Bool {
        guard let cbError = error as? CBError else { return false }
        switch cbError.code {
        case .encryptionTimedOut, .connectionTimeout:
            return true
        default:
            return false
        }
    }
}

extension GarminBLECentral: @preconcurrency CBCentralManagerDelegate {
    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            let restored = restoredPeripherals
            restoredPeripherals = []
            for peripheral in restored {
                desiredConnections.insert(peripheral.identifier)
                attach(peripheral)
            }
            reattachDesiredConnections()
        } else {
            reconnectTask?.cancel()
            connecting.removeAll()
        }
        delegate?.garminCentral(self, didUpdateState: central.state)
    }

    private func reattachDesiredConnections() {
        for identifier in desiredConnections {
            if let existing = connections[identifier], existing.peripheral.state == .connected {
                continue
            }
            connections.removeValue(forKey: identifier)
            if let peripheral = central.retrievePeripherals(withIdentifiers: [identifier]).first {
                attach(peripheral)
            }
        }
    }

    public func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        let peripherals = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] ?? []
        for peripheral in peripherals {
            restoredPeripherals.append(peripheral)
        }
    }

    public func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? peripheral.name
        delegate?.garminCentral(
            self,
            didDiscover: DiscoveredGarminDevice(identifier: peripheral.identifier, name: name, rssi: RSSI.intValue)
        )
        if pendingIdentifierConnects.remove(peripheral.identifier) != nil {
            attach(peripheral)
        }
    }

    public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connecting.remove(peripheral.identifier)
        startConnection(for: peripheral)
    }

    public func centralManager(
        _ central: CBCentralManager,
        didFailToConnect peripheral: CBPeripheral,
        error: Error?
    ) {
        connecting.remove(peripheral.identifier)
        peripherals.removeValue(forKey: peripheral.identifier)
        let device = DiscoveredGarminDevice(peripheral: peripheral, rssi: 0)
        delegate?.garminCentral(self, didFailToConnect: device, error: error)
        if isUnhealthyDisconnect(error) {
            desiredConnections.remove(peripheral.identifier)
            return
        }
        scheduleReconnect(to: peripheral)
    }

    public func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: Error?
    ) {
        let identifier = peripheral.identifier
        peripherals.removeValue(forKey: identifier)
        guard let connection = connections.removeValue(forKey: identifier) else { return }
        if intentionalDisconnects.remove(identifier) != nil {
            reconnectPolicy.reset()
            delegate?.garminCentral(self, didDisconnect: connection, willAttemptReconnect: false)
            return
        }
        if isUnhealthyDisconnect(error) {
            reconnectPolicy.reset()
            desiredConnections.remove(identifier)
            delegate?.garminCentral(self, didDisconnect: connection, willAttemptReconnect: false)
            return
        }
        scheduleReconnect(to: peripheral)
        delegate?.garminCentral(self, didDisconnect: connection, willAttemptReconnect: true)
    }
}
#endif
