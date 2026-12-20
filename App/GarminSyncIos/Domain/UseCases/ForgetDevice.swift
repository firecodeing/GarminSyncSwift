// sourcery: AutoMockable
@MainActor
protocol ForgetDeviceUseCaseProtocol {
    func execute()
}

// sourcery: AutoMockable
@MainActor
struct ForgetDeviceUseCase: ForgetDeviceUseCaseProtocol {
    private let store: DeviceRegistrationRepository

    init(store: DeviceRegistrationRepository) {
        self.store = store
    }

    func execute() {
        store.forgetDevice()
    }
}
