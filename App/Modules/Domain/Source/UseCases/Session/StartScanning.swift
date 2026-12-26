// sourcery: AutoMockable
public protocol StartScanningUseCaseProtocol: Sendable {
    func execute() async
}

// sourcery: AutoMockable
public struct StartScanningUseCase: StartScanningUseCaseProtocol {
    private let repository: any GarminDeviceRepository

    public init(repository: any GarminDeviceRepository) {
        self.repository = repository
    }

    public func execute() async {
        await repository.startScanning()
    }
}
