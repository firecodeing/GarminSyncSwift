// sourcery: AutoMockable
@MainActor
protocol ResetSyncedFlagsUseCaseProtocol {
    func execute()
}

// sourcery: AutoMockable
@MainActor
struct ResetSyncedFlagsUseCase: ResetSyncedFlagsUseCaseProtocol {
    private let repository: GarminFileSyncRepository

    init(repository: GarminFileSyncRepository) {
        self.repository = repository
    }

    func execute() {
        repository.resetSyncedFlags()
    }
}
