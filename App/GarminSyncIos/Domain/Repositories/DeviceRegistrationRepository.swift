import Combine
import Foundation

// sourcery: AutoMockable
@MainActor
protocol DeviceRegistrationRepository: AnyObject {
    var isDeviceRegistered: Bool { get }
    var isDeviceRegisteredPublisher: AnyPublisher<Bool, Never> { get }
    var lastConnectedDeviceId: UUID? { get set }
    var lastConnectedDeviceIdPublisher: AnyPublisher<UUID?, Never> { get }

    func updateLastConnectedDevice(_ device: GarminDevice?)
    func markDeviceRegistered()
    func forgetDevice()
}
