@testable import GarminSyncIos

@MainActor
final class StubRequestGarminFileListUseCase: RequestGarminFileListUseCaseProtocol {
    var executeCallCount = 0

    func execute() {
        executeCallCount += 1
    }
}
