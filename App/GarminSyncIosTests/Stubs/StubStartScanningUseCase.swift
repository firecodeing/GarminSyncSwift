@testable import GarminSyncIos

@MainActor
final class StubStartScanningUseCase: StartScanningUseCaseProtocol {
    var executeCallCount = 0

    func execute() {
        executeCallCount += 1
    }
}
