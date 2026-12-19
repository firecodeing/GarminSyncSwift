@testable import GarminSyncIos

@MainActor
final class StubStopScanningUseCase: StopScanningUseCase {
    var executeCallCount = 0

    func execute() {
        executeCallCount += 1
    }
}
