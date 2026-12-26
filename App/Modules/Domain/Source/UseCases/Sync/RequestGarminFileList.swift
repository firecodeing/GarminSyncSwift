// sourcery: AutoMockable
public protocol RequestGarminFileListUseCaseProtocol: Sendable {
    func execute() async
}

// sourcery: AutoMockable
public struct RequestGarminFileListUseCase: RequestGarminFileListUseCaseProtocol {
    private let repository: any GarminFileSyncRepository

    public init(repository: any GarminFileSyncRepository) {
        self.repository = repository
    }

    public func execute() async {
        await repository.requestFileList()
    }
}
