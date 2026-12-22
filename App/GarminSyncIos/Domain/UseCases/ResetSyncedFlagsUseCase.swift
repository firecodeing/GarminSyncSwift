// sourcery: AutoMockable
protocol ResetSyncedFlagsUseCaseProtocol: Sendable {
    func execute() async
}

// sourcery: AutoMockable
struct ResetSyncedFlagsUseCase: ResetSyncedFlagsUseCaseProtocol {
    private let repository: any GarminFileSyncRepository

    init(repository: any GarminFileSyncRepository) {
        self.repository = repository
    }

    func execute() async {
        await repository.resetSyncedFlags()
    }
}
