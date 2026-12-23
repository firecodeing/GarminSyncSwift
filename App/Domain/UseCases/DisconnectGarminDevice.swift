// sourcery: AutoMockable
public protocol DisconnectGarminDeviceUseCaseProtocol: Sendable {
    func execute() async
}

// sourcery: AutoMockable
public struct DisconnectGarminDeviceUseCase: DisconnectGarminDeviceUseCaseProtocol {
    private let repository: any GarminDeviceRepository

    public init(repository: any GarminDeviceRepository) {
        self.repository = repository
    }

    public func execute() async {
        await repository.disconnect()
    }
}
