import Foundation

public struct DeviceRegistrationSnapshot {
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
            isDeviceRegistered: store.isDeviceRegisteredStream
        )
    }
}
