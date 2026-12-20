@MainActor
protocol StopScanningUseCaseProtocol {
    func execute()
}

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
