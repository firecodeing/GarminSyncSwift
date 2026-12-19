@testable import GarminSyncIos

@MainActor
final class StubRequestGarminFileListUseCase: RequestGarminFileListUseCase {
    var executeCallCount = 0

    func execute() {
        executeCallCount += 1
    }
}
