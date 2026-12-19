@testable import GarminSyncIos

@MainActor
final class StubDisconnectGarminDeviceUseCase: DisconnectGarminDeviceUseCase {
    var executeCallCount = 0

    func execute() {
        executeCallCount += 1
    }
}
