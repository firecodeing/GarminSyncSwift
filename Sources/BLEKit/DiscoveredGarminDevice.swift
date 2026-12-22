#if canImport(CoreBluetooth)
import CoreBluetooth

public struct DiscoveredGarminDevice: Equatable {
    public let identifier: UUID
    public let name: String?
    public let rssi: Int

    public init(identifier: UUID, name: String? = nil, rssi: Int = 0) {
        self.identifier = identifier
        self.name = name
        self.rssi = rssi
    }

    init(peripheral: CBPeripheral, rssi: Int) {
        self.init(identifier: peripheral.identifier, name: peripheral.name, rssi: rssi)
    }
}
#endif
