import Combine

struct DeviceRegistrationSnapshot {
    let isDeviceRegistered: AnyPublisher<Bool, Never>
}

@MainActor
protocol DeviceRegistrationUseCaseProtocol {
    func execute() -> DeviceRegistrationSnapshot
}

@MainActor
struct DeviceRegistrationUseCase: DeviceRegistrationUseCaseProtocol {
    private let store: DeviceRegistrationStore

    init(store: DeviceRegistrationStore) {
        self.store = store
    }

    func execute() -> DeviceRegistrationSnapshot {
        DeviceRegistrationSnapshot(
            isDeviceRegistered: store.isDeviceRegisteredPublisher
        )
    }
}
