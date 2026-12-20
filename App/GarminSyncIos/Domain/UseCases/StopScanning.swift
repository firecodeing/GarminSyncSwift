// sourcery: AutoMockable
@MainActor
protocol StopScanningUseCaseProtocol {
    func execute()
}

// sourcery: AutoMockable
@MainActor
struct StopScanningUseCase: StopScanningUseCaseProtocol {
    private let repository: GarminDeviceRepository

    init(repository: GarminDeviceRepository) {
        self.repository = repository
    }

    func execute() {
        repository.stopScanning()
    }
}
