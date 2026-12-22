// sourcery: AutoMockable
protocol StartScanningUseCaseProtocol: Sendable {
    func execute() async
}

// sourcery: AutoMockable
struct StartScanningUseCase: StartScanningUseCaseProtocol {
    private let repository: any GarminDeviceRepository

    init(repository: any GarminDeviceRepository) {
        self.repository = repository
    }

    func execute() async {
        await repository.startScanning()
    }
}
