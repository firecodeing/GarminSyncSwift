import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct DeviceRegistrationViewModelTests {
    @Test
    func publishedFlagFollowsUseCasePublisher() {
        let useCase = StubDeviceRegistrationUseCase()
        let sut = DeviceRegistrationViewModel(useCase: useCase)
        #expect(sut.isDeviceRegistered == false)

        useCase.isDeviceRegisteredSubject.send(true)
        #expect(sut.isDeviceRegistered == true)

        useCase.isDeviceRegisteredSubject.send(false)
        #expect(sut.isDeviceRegistered == false)
    }

    @Test
    func publishedFlagReflectsPersistedRegistration() {
        UserDefaults.standard.removeObject(forKey: "hasRegisteredDevice")
        let store = DeviceRegistrationStore()
        store.markDeviceRegistered()
        let useCase = DeviceRegistrationUseCase(store: store)

        let sut = DeviceRegistrationViewModel(useCase: useCase)

        #expect(sut.isDeviceRegistered == true)
    }
}
