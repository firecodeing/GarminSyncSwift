@testable import GarminSyncIos

@MainActor
final class StubConnectGarminDeviceUseCase: ConnectGarminDeviceUseCase {
    var executeCallCount = 0
    var executedWith: GarminDevice?

    func execute(to device: GarminDevice) {
        executeCallCount += 1
        executedWith = device
    }
}
