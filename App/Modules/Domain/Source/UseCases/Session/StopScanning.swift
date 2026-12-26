// sourcery: AutoMockable
public protocol StopScanningUseCaseProtocol: Sendable {
    func execute() async
}

// sourcery: AutoMockable
public struct StopScanningUseCase: StopScanningUseCaseProtocol {
    private let repository: any GarminDeviceRepository

    public init(repository: any GarminDeviceRepository) {
        self.repository = repository
    }

    public func execute() async {
        await repository.stopScanning()
    }
}
