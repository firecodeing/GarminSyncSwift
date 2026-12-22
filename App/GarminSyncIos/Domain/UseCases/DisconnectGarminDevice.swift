// sourcery: AutoMockable
protocol DisconnectGarminDeviceUseCaseProtocol: Sendable {
    func execute() async
}

// sourcery: AutoMockable
struct DisconnectGarminDeviceUseCase: DisconnectGarminDeviceUseCaseProtocol {
    private let repository: any GarminDeviceRepository

    init(repository: any GarminDeviceRepository) {
        self.repository = repository
    }

    func execute() async {
        await repository.disconnect()
    }
}
