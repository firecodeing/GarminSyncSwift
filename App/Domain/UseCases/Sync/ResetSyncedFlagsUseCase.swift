// sourcery: AutoMockable
public protocol ResetSyncedFlagsUseCaseProtocol: Sendable {
    var progress: AsyncStream<SyncedFlagsResetProgress> { get }
    func execute() async
}

// sourcery: AutoMockable
public struct ResetSyncedFlagsUseCase: ResetSyncedFlagsUseCaseProtocol {
    private let repository: any GarminFileSyncRepository

    public var progress: AsyncStream<SyncedFlagsResetProgress> { repository.syncedFlagsResetProgress }

    public init(repository: any GarminFileSyncRepository) {
        self.repository = repository
    }

    public func execute() async {
        await repository.resetSyncedFlags()
    }
}
