// sourcery: AutoMockable
@MainActor
protocol ConnectGarminDeviceUseCaseProtocol {
    func execute(to device: GarminDevice)
}

// sourcery: AutoMockable
@MainActor
struct ConnectGarminDeviceUseCase: ConnectGarminDeviceUseCaseProtocol {
    private let repository: GarminDeviceRepository

    init(repository: GarminDeviceRepository) {
        self.repository = repository
    }

    func execute(to device: GarminDevice) {
        repository.connect(to: device)
    }
}
