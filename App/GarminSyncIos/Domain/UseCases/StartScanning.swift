@MainActor
protocol StartScanningUseCase {
    func execute()
}

@MainActor
struct StartScanning: StartScanningUseCase {
    private let repository: GarminDeviceRepository

    init(repository: GarminDeviceRepository) {
        self.repository = repository
    }

    func execute() {
        repository.startScanning()
    }
}
