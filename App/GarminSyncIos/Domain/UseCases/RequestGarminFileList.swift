// sourcery: AutoMockable
protocol RequestGarminFileListUseCaseProtocol: Sendable {
    func execute() async
}

// sourcery: AutoMockable
struct RequestGarminFileListUseCase: RequestGarminFileListUseCaseProtocol {
    private let repository: any GarminFileSyncRepository

    init(repository: any GarminFileSyncRepository) {
        self.repository = repository
    }

    func execute() async {
        await repository.requestFileList()
    }
}
