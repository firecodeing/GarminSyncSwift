// sourcery: AutoMockable
@MainActor
protocol StartScanningUseCaseProtocol {
    func execute()
}

// sourcery: AutoMockable
@MainActor
struct StartScanningUseCase: StartScanningUseCaseProtocol {
    private let repository: GarminDeviceRepository

    init(repository: GarminDeviceRepository) {
        self.repository = repository
    }

    func execute() {
        repository.startScanning()
    }
}
