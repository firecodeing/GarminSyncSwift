// sourcery: AutoMockable
public protocol ConnectGarminDeviceUseCaseProtocol: Sendable {
    func execute(to device: GarminDevice) async
}

// sourcery: AutoMockable
public struct ConnectGarminDeviceUseCase: ConnectGarminDeviceUseCaseProtocol {
    private let repository: any GarminDeviceRepository

    public init(repository: any GarminDeviceRepository) {
        self.repository = repository
    }

    public func execute(to device: GarminDevice) async {
        await repository.connect(to: device)
    }
}
