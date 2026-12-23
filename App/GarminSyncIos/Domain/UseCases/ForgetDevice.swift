// sourcery: AutoMockable
protocol ForgetDeviceUseCaseProtocol: Sendable {
    func execute() async
}

// sourcery: AutoMockable
struct ForgetDeviceUseCase: ForgetDeviceUseCaseProtocol {
    private let store: any DeviceRegistrationRepository

    init(store: any DeviceRegistrationRepository) {
        self.store = store
    }

    func execute() async {
        await store.forgetDevice()
    }
}
