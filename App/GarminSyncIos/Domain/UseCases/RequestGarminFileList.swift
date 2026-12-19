@MainActor
protocol RequestGarminFileListUseCase {
    func execute()
}

@MainActor
struct RequestGarminFileList: RequestGarminFileListUseCase {
    private let repository: GarminFileSyncRepository

    init(repository: GarminFileSyncRepository) {
        self.repository = repository
    }

    func execute() {
        repository.requestFileList()
    }
}
