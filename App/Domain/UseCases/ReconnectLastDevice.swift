// sourcery: AutoMockable
public protocol ReconnectLastDeviceUseCaseProtocol: Sendable {
    func execute() async
}

// sourcery: AutoMockable
public struct ReconnectLastDeviceUseCase: ReconnectLastDeviceUseCaseProtocol {
    private let repository: any GarminDeviceRepository

    public init(repository: any GarminDeviceRepository) {
        self.repository = repository
    }

    public func execute() async {
        await repository.reconnectToLastDevice()
    }
}
