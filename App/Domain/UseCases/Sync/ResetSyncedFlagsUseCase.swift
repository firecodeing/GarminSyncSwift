// sourcery: AutoMockable
public protocol ResetSyncedFlagsUseCaseProtocol: Sendable {
    func execute() async
}

// sourcery: AutoMockable
public struct ResetSyncedFlagsUseCase: ResetSyncedFlagsUseCaseProtocol {
    private let repository: any GarminFileSyncRepository

    public init(repository: any GarminFileSyncRepository) {
        self.repository = repository
    }

    public func execute() async {
        await repository.resetSyncedFlags()
    }
}
