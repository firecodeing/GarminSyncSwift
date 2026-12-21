import Combine

struct DeviceRegistrationSnapshot {
    let isDeviceRegistered: AnyPublisher<Bool, Never>
}

// sourcery: AutoMockable
@MainActor
protocol DeviceRegistrationUseCaseProtocol {
    func execute() -> DeviceRegistrationSnapshot
}

@MainActor
struct DeviceRegistrationUseCase: DeviceRegistrationUseCaseProtocol {
    private let store: DeviceRegistrationRepository

    init(store: DeviceRegistrationRepository) {
        self.store = store
    }

    func execute() -> DeviceRegistrationSnapshot {
        DeviceRegistrationSnapshot(
            isDeviceRegistered: store.isDeviceRegisteredPublisher
        )
    }
}
