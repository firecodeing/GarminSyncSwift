import Combine
import Testing
@testable import GarminSyncIos

@MainActor
struct DeviceRegistrationViewModelTests {
    @Test
    func publishedFlagFollowsUseCasePublisher() {
        let useCase = DeviceRegistrationUseCaseProtocolMock()
        let isDeviceRegisteredSubject = CurrentValueSubject<Bool, Never>(false)
        useCase.executeDeviceRegistrationSnapshotReturnValue = DeviceRegistrationSnapshot(
            isDeviceRegistered: isDeviceRegisteredSubject.eraseToAnyPublisher()
        )
        let forgetUseCase = ForgetDeviceUseCaseProtocolMock()
        let sut = DeviceRegistrationViewModel(useCase: useCase, forgetDeviceUseCase: forgetUseCase)
        #expect(sut.isDeviceRegistered == false)

        isDeviceRegisteredSubject.send(true)
        #expect(sut.isDeviceRegistered == true)

        isDeviceRegisteredSubject.send(false)
        #expect(sut.isDeviceRegistered == false)
    }

    @Test
    func publishedFlagReflectsPersistedRegistration() {
        let store = DeviceRegistrationRepositoryMock()
        store.underlyingIsDeviceRegisteredPublisher = Just(true).eraseToAnyPublisher()
        let useCase = DeviceRegistrationUseCase(store: store)
        let forgetUseCase = ForgetDeviceUseCase(store: store)

        let sut = DeviceRegistrationViewModel(useCase: useCase, forgetDeviceUseCase: forgetUseCase)

        #expect(sut.isDeviceRegistered == true)
    }

    @Test
    func forgetDeviceCallsUseCase() {
        let useCase = DeviceRegistrationUseCaseProtocolMock()
        let isDeviceRegisteredSubject = CurrentValueSubject<Bool, Never>(false)
        useCase.executeDeviceRegistrationSnapshotReturnValue = DeviceRegistrationSnapshot(
            isDeviceRegistered: isDeviceRegisteredSubject.eraseToAnyPublisher()
        )
        let forgetUseCase = ForgetDeviceUseCaseProtocolMock()
        let sut = DeviceRegistrationViewModel(useCase: useCase, forgetDeviceUseCase: forgetUseCase)

        sut.forgetDevice()

        #expect(forgetUseCase.executeVoidCallsCount == 1)
    }
}
