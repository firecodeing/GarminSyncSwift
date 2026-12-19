@MainActor
protocol ConnectGarminDeviceUseCase {
    func execute(to device: GarminDevice)
}

@MainActor
struct ConnectGarminDevice: ConnectGarminDeviceUseCase {
    private let repository: GarminDeviceRepository

    init(repository: GarminDeviceRepository) {
        self.repository = repository
    }

    func execute(to device: GarminDevice) {
        repository.connect(to: device)
    }
}
