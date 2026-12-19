@testable import GarminSyncIos

@MainActor
final class StubStartScanningUseCase: StartScanningUseCase {
    var executeCallCount = 0

    func execute() {
        executeCallCount += 1
    }
}
