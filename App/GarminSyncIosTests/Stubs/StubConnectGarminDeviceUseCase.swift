@testable import GarminSyncIos

@MainActor
final class StubConnectGarminDeviceUseCase: ConnectGarminDeviceUseCaseProtocol {
    var executeCallCount = 0
    var executedWith: GarminDevice?

    func execute(to device: GarminDevice) {
        executeCallCount += 1
        executedWith = device
    }
}
