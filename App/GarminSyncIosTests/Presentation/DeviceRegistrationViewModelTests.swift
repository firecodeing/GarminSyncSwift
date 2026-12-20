import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct DeviceRegistrationViewModelTests {
    @Test
    func publishedFlagFollowsUseCasePublisher() {
        let useCase = StubDeviceRegistrationUseCase()
        let forgetUseCase = StubForgetDeviceUseCase()
        let sut = DeviceRegistrationViewModel(useCase: useCase, forgetDeviceUseCase: forgetUseCase)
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
        let forgetUseCase = ForgetDeviceUseCase(store: store)

        let sut = DeviceRegistrationViewModel(useCase: useCase, forgetDeviceUseCase: forgetUseCase)

        #expect(sut.isDeviceRegistered == true)
    }

    @Test
    func forgetDeviceCallsUseCase() {
        let useCase = StubDeviceRegistrationUseCase()
        let forgetUseCase = StubForgetDeviceUseCase()
        let sut = DeviceRegistrationViewModel(useCase: useCase, forgetDeviceUseCase: forgetUseCase)

        sut.forgetDevice()

        #expect(forgetUseCase.executeCallCount == 1)
    }
}
