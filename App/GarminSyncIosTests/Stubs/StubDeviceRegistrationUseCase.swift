import Combine
@testable import GarminSyncIos

@MainActor
final class StubDeviceRegistrationUseCase: DeviceRegistrationUseCaseProtocol {
    let isDeviceRegisteredSubject = CurrentValueSubject<Bool, Never>(false)

    func execute() -> DeviceRegistrationSnapshot {
        DeviceRegistrationSnapshot(
            isDeviceRegistered: isDeviceRegisteredSubject.eraseToAnyPublisher()
        )
    }
}
