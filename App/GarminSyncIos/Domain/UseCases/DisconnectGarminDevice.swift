@MainActor
protocol DisconnectGarminDeviceUseCaseProtocol {
    func execute()
}

@MainActor
struct DisconnectGarminDeviceUseCase: DisconnectGarminDeviceUseCaseProtocol {
    private let repository: GarminDeviceRepository

    init(repository: GarminDeviceRepository) {
        self.repository = repository
    }

    func execute() {
        repository.disconnect()
    }
}
