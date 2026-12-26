// sourcery: AutoMockable
public protocol StartGarminPairingUseCaseProtocol: Sendable {
    func execute(to device: GarminDevice) async
}

// sourcery: AutoMockable
public struct StartGarminPairingUseCase: StartGarminPairingUseCaseProtocol {
    private let repository: any GarminDeviceRepository

    public init(repository: any GarminDeviceRepository) {
        self.repository = repository
    }

    public func execute(to device: GarminDevice) async {
        await repository.startPairing(to: device)
    }
}
