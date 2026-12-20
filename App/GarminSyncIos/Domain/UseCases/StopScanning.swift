// sourcery: AutoMockable
protocol StopScanningUseCaseProtocol {
    func execute()
}

// sourcery: AutoMockable
struct StopScanningUseCase: StopScanningUseCaseProtocol {
    private let repository: GarminDeviceRepository

    init(repository: GarminDeviceRepository) {
        self.repository = repository
    }

    func execute() {
        repository.stopScanning()
    }
}
