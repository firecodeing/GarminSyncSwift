import Combine
@testable import GarminSyncIos

@MainActor
final class StubDeviceRegistrationUseCase: DeviceRegistrationUseCaseProtocol {
    let isDeviceRegisteredSubject = CurrentValueSubject<Bool, Never>(false)

    var isDeviceRegistered: AnyPublisher<Bool, Never> {
        isDeviceRegisteredSubject.eraseToAnyPublisher()
    }
}
