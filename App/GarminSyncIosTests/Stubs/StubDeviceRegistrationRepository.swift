import Combine
import Foundation
@testable import GarminSyncIos

@MainActor
final class StubDeviceRegistrationRepository: DeviceRegistrationRepository {
    var updateLastConnectedDeviceCallCount = 0
    var markDeviceRegisteredCallCount = 0
    var forgetDeviceCallCount = 0
    var lastConnectedDeviceId: UUID?

    let registrationSubject = CurrentValueSubject<Bool, Never>(false)

    var isDeviceRegistered: Bool {
        registrationSubject.value
    }

    var isDeviceRegisteredPublisher: AnyPublisher<Bool, Never> {
        registrationSubject.eraseToAnyPublisher()
    }

    func updateLastConnectedDevice(_ device: GarminDevice?) {
        updateLastConnectedDeviceCallCount += 1
        lastConnectedDeviceId = device?.id
    }

    func markDeviceRegistered() {
        markDeviceRegisteredCallCount += 1
        registrationSubject.send(true)
    }

    func forgetDevice() {
        forgetDeviceCallCount += 1
        registrationSubject.send(false)
    }
}
