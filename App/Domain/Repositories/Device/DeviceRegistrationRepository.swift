import Foundation

// sourcery: AutoMockable
/// Device registration contract. The small synchronous accessors are
/// protected by a `Mutex` in the conforming store (concurrent threads may
/// read them); state changes are published through async streams, and the
/// mutating commands are `async`.
public protocol DeviceRegistrationRepository: AnyObject, Sendable {
    var isDeviceRegistered: Bool { get }
    var isDeviceRegisteredStream: AsyncStream<Bool> { get }
    var lastConnectedDeviceId: UUID? { get set }
    var lastConnectedDeviceIdStream: AsyncStream<UUID?> { get }

    func updateLastConnectedDevice(_ device: GarminDevice?) async
    func markDeviceRegistered() async
    func forgetDevice() async
}
