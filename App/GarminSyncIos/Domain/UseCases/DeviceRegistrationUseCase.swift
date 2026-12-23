import Foundation

struct DeviceRegistrationSnapshot {
    let isDeviceRegistered: AsyncStream<Bool>
}

// sourcery: AutoMockable
protocol DeviceRegistrationUseCaseProtocol: Sendable {
    func execute() -> DeviceRegistrationSnapshot
}

// sourcery: AutoMockable
struct DeviceRegistrationUseCase: DeviceRegistrationUseCaseProtocol {
    private let store: any DeviceRegistrationRepository

    init(store: any DeviceRegistrationRepository) {
        self.store = store
    }

    func execute() -> DeviceRegistrationSnapshot {
        DeviceRegistrationSnapshot(
            isDeviceRegistered: store.isDeviceRegisteredStream
        )
    }
}
