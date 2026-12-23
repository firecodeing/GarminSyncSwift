// sourcery: AutoMockable
protocol ReconnectLastDeviceUseCaseProtocol: Sendable {
    func execute() async
}

// sourcery: AutoMockable
struct ReconnectLastDeviceUseCase: ReconnectLastDeviceUseCaseProtocol {
    private let repository: any GarminDeviceRepository

    init(repository: any GarminDeviceRepository) {
        self.repository = repository
    }

    func execute() async {
        await repository.reconnectToLastDevice()
    }
}
