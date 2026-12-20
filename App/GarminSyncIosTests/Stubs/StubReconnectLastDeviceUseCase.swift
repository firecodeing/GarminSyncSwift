@testable import GarminSyncIos

@MainActor
final class StubReconnectLastDeviceUseCase: ReconnectLastDeviceUseCase {
    var executeCallCount = 0

    func execute() {
        executeCallCount += 1
    }
}
