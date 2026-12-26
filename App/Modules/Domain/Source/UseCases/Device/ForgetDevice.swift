// sourcery: AutoMockable
public protocol ForgetDeviceUseCaseProtocol: Sendable {
    func execute() async
}

// sourcery: AutoMockable
public struct ForgetDeviceUseCase: ForgetDeviceUseCaseProtocol {
    private let store: any DeviceRegistrationRepository

    public init(store: any DeviceRegistrationRepository) {
        self.store = store
    }

    public func execute() async {
        await store.forgetDevice()
    }
}
