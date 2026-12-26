import Foundation

public struct DeviceRegistrationSnapshot {
    /// The registration state at the moment of the call, so a freshly
    /// launched app renders its first frame with the right root screen
    /// instead of flashing the pairing flow until the stream delivers.
    public let isDeviceRegisteredNow: Bool
    public let isDeviceRegistered: AsyncStream<Bool>
}

// sourcery: AutoMockable
public protocol DeviceRegistrationUseCaseProtocol: Sendable {
    func execute() -> DeviceRegistrationSnapshot
}

// sourcery: AutoMockable
public struct DeviceRegistrationUseCase: DeviceRegistrationUseCaseProtocol {
    private let store: any DeviceRegistrationRepository

    public init(store: any DeviceRegistrationRepository) {
        self.store = store
    }

    public func execute() -> DeviceRegistrationSnapshot {
        DeviceRegistrationSnapshot(
            isDeviceRegisteredNow: store.isDeviceRegistered,
            isDeviceRegistered: store.isDeviceRegisteredStream
        )
    }
}
