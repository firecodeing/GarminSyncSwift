@testable import GarminSyncIos

@MainActor
final class StubStopScanningUseCase: StopScanningUseCaseProtocol {
    var executeCallCount = 0

    func execute() {
        executeCallCount += 1
    }
}
