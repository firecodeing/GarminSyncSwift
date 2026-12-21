import Testing
@testable import GarminSyncIos

@MainActor
struct ForgetDeviceUseCaseTests {
    @Test
    func executeCallsStoreForgetDevice() {
        let store = DeviceRegistrationRepositoryMock()
        store.underlyingIsDeviceRegistered = true
        store.forgetDeviceVoidClosure = { store.underlyingIsDeviceRegistered = false }
        #expect(store.isDeviceRegistered)

        let sut = ForgetDeviceUseCase(store: store)
        sut.execute()

        #expect(!store.isDeviceRegistered)
        #expect(store.forgetDeviceVoidCallsCount == 1)
    }
}
