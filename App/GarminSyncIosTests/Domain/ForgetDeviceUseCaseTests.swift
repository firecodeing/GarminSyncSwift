import Testing
@testable import GarminSyncIos

@MainActor
struct ForgetDeviceUseCaseTests {
    @Test
    func executeCallsStoreForgetDevice() {
        let store = StubDeviceRegistrationRepository()
        store.markDeviceRegistered()
        #expect(store.isDeviceRegistered)

        let sut = ForgetDeviceUseCase(store: store)
        sut.execute()

        #expect(!store.isDeviceRegistered)
        #expect(store.forgetDeviceCallCount == 1)
    }
}
