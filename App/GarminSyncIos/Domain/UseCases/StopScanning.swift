// sourcery: AutoMockable
protocol StopScanningUseCaseProtocol: Sendable {
    func execute() async
}

// sourcery: AutoMockable
struct StopScanningUseCase: StopScanningUseCaseProtocol {
    private let repository: any GarminDeviceRepository

    init(repository: any GarminDeviceRepository) {
        self.repository = repository
    }

    func execute() async {
        await repository.stopScanning()
    }
}
