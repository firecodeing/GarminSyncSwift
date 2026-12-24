// sourcery: AutoMockable
public protocol ConfirmGarminPairingUseCaseProtocol: Sendable {
    func execute() async
}

// sourcery: AutoMockable
public struct ConfirmGarminPairingUseCase: ConfirmGarminPairingUseCaseProtocol {
    private let repository: any GarminDeviceRepository

    public init(repository: any GarminDeviceRepository) {
        self.repository = repository
    }

    public func execute() async {
        await repository.confirmPairing()
    }
}
