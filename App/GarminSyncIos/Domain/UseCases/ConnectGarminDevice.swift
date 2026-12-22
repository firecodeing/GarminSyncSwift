// sourcery: AutoMockable
protocol ConnectGarminDeviceUseCaseProtocol: Sendable {
    func execute(to device: GarminDevice) async
}

// sourcery: AutoMockable
struct ConnectGarminDeviceUseCase: ConnectGarminDeviceUseCaseProtocol {
    private let repository: any GarminDeviceRepository

    init(repository: any GarminDeviceRepository) {
        self.repository = repository
    }

    func execute(to device: GarminDevice) async {
        await repository.connect(to: device)
    }
}
