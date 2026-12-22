import Testing
@testable import GarminSyncIos

struct ForgetDeviceUseCaseTests {
    @Test
    func executeCallsStoreForgetDevice() async {
        let store = DeviceRegistrationRepositoryMock()
        store.underlyingIsDeviceRegistered = true
        store.forgetDeviceVoidClosure = { store.underlyingIsDeviceRegistered = false }
        #expect(store.isDeviceRegistered)

        let sut = ForgetDeviceUseCase(store: store)
        await sut.execute()

        #expect(!store.isDeviceRegistered)
        #expect(store.forgetDeviceVoidCallsCount == 1)
    }
}
