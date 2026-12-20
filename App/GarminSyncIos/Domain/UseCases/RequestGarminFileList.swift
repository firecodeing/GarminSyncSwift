// sourcery: AutoMockable
protocol RequestGarminFileListUseCaseProtocol {
    func execute()
}

// sourcery: AutoMockable
struct RequestGarminFileListUseCase: RequestGarminFileListUseCaseProtocol {
    private let repository: GarminFileSyncRepository

    init(repository: GarminFileSyncRepository) {
        self.repository = repository
    }

    func execute() {
        repository.requestFileList()
    }
}
