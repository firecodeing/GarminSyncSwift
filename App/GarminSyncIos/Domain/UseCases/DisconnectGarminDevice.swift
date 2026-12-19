@MainActor
protocol DisconnectGarminDeviceUseCase {
    func execute()
}

@MainActor
struct DisconnectGarminDevice: DisconnectGarminDeviceUseCase {
    private let repository: GarminDeviceRepository

    init(repository: GarminDeviceRepository) {
        self.repository = repository
    }

    func execute() {
        repository.disconnect()
    }
}
