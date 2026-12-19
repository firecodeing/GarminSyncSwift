@MainActor
protocol StopScanningUseCase {
    func execute()
}

@MainActor
struct StopScanning: StopScanningUseCase {
    private let repository: GarminDeviceRepository

    init(repository: GarminDeviceRepository) {
        self.repository = repository
    }

    func execute() {
        repository.stopScanning()
    }
}
