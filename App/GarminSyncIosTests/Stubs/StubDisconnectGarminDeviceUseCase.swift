@testable import GarminSyncIos

@MainActor
final class StubDisconnectGarminDeviceUseCase: DisconnectGarminDeviceUseCaseProtocol {
    var executeCallCount = 0

    func execute() {
        executeCallCount += 1
    }
}
