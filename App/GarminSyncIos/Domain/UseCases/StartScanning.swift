// sourcery: AutoMockable
protocol StartScanningUseCaseProtocol {
    func execute()
}

// sourcery: AutoMockable
struct StartScanningUseCase: StartScanningUseCaseProtocol {
    private let repository: GarminDeviceRepository

    init(repository: GarminDeviceRepository) {
        self.repository = repository
    }

    func execute() {
        repository.startScanning()
    }
}
