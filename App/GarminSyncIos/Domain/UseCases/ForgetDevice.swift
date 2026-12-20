// sourcery: AutoMockable
@MainActor
protocol ForgetDeviceUseCaseProtocol {
    func execute()
}

// sourcery: AutoMockable
@MainActor
struct ForgetDeviceUseCase: ForgetDeviceUseCaseProtocol {
    private let store: DeviceRegistrationStore

    init(store: DeviceRegistrationStore) {
        self.store = store
    }

    func execute() {
        store.forgetDevice()
    }
}
