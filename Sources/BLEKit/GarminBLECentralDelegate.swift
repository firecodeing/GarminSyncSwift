#if canImport(CoreBluetooth)
import CoreBluetooth

public protocol GarminBLECentralDelegate: AnyObject {
    func garminCentral(_ central: GarminBLECentral, didUpdateState state: CBManagerState)
    func garminCentral(_ central: GarminBLECentral, didDiscover device: DiscoveredGarminDevice)
    func garminCentral(_ central: GarminBLECentral, didConnect connection: GarminPeripheralConnection)
    func garminCentral(
        _ central: GarminBLECentral,
        didDisconnect connection: GarminPeripheralConnection,
        willAttemptReconnect: Bool
    )
    func garminCentral(
        _ central: GarminBLECentral,
        didFailToConnect device: DiscoveredGarminDevice,
        error: (any Error)?
    )
}

extension GarminBLECentralDelegate {
    public func garminCentral(_ central: GarminBLECentral, didUpdateState state: CBManagerState) {}

    public func garminCentral(_ central: GarminBLECentral, didDiscover device: DiscoveredGarminDevice) {}

    public func garminCentral(_ central: GarminBLECentral, didConnect connection: GarminPeripheralConnection) {}

    public func garminCentral(
        _ central: GarminBLECentral,
        didDisconnect connection: GarminPeripheralConnection,
        willAttemptReconnect: Bool
    ) {}

    public func garminCentral(
        _ central: GarminBLECentral,
        didFailToConnect device: DiscoveredGarminDevice,
        error: (any Error)?
    ) {}
}
#endif
