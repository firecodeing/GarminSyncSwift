import Combine

@MainActor
protocol DeviceRegistrationUseCaseProtocol {
    var isDeviceRegistered: AnyPublisher<Bool, Never> { get }
}

@MainActor
struct DeviceRegistrationUseCase: DeviceRegistrationUseCaseProtocol {
    private let store: DeviceRegistrationStore

    init(store: DeviceRegistrationStore) {
        self.store = store
    }

    var isDeviceRegistered: AnyPublisher<Bool, Never> {
        store.isDeviceRegisteredPublisher
    }
}
