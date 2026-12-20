@testable import GarminSyncIos

@MainActor
final class StubForgetDeviceUseCase: ForgetDeviceUseCaseProtocol {
    var executeCallCount = 0

    func execute() {
        executeCallCount += 1
    }
}
