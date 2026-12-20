import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct ForgetDeviceUseCaseTests {
    @Test
    func executeCallsStoreForgetDevice() {
        UserDefaults.standard.removeObject(forKey: "hasRegisteredDevice")
        let store = DeviceRegistrationStore()
        store.markDeviceRegistered()
        #expect(store.isDeviceRegistered)

        let sut = ForgetDeviceUseCase(store: store)
        sut.execute()

        #expect(!store.isDeviceRegistered)
        #expect(!UserDefaults.standard.bool(forKey: "hasRegisteredDevice"))
    }
}
