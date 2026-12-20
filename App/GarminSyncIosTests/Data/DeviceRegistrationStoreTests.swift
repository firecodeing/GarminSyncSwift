import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct DeviceRegistrationStoreTests {
    @Test
    func markDeviceRegisteredPersistsFlag() {
        resetKeys()
        let store = DeviceRegistrationStore()

        store.markDeviceRegistered()

        #expect(store.isDeviceRegistered)
        #expect(UserDefaults.standard.bool(forKey: "hasRegisteredDevice"))
    }

    @Test
    func registrationFlagSurvivesDisconnect() {
        resetKeys()
        let store = DeviceRegistrationStore()
        store.markDeviceRegistered()

        store.updateLastConnectedDevice(nil)

        #expect(store.isDeviceRegistered)
        #expect(UserDefaults.standard.bool(forKey: "hasRegisteredDevice"))
    }

    @Test
    func registrationFlagPersistsAcrossStoreInstances() {
        resetKeys()
        let firstStore = DeviceRegistrationStore()
        firstStore.markDeviceRegistered()

        let secondStore = DeviceRegistrationStore()

        #expect(secondStore.isDeviceRegistered)
    }

    @Test
    func lastConnectedDeviceIdClearsOnNil() {
        resetKeys()
        let store = DeviceRegistrationStore()
        let device = GarminDevice(id: UUID(), name: "vívoactive 5")
        store.updateLastConnectedDevice(device)
        #expect(store.lastConnectedDeviceId == device.id)

        store.updateLastConnectedDevice(nil)

        #expect(store.lastConnectedDeviceId == nil)
        #expect(UserDefaults.standard.string(forKey: "lastConnectedDeviceId") == nil)
    }

    @Test
    func lastConnectedDeviceIdSurvivesRegistrationFlag() {
        resetKeys()
        let store = DeviceRegistrationStore()
        let device = GarminDevice(id: UUID(), name: "vívoactive 5")
        store.updateLastConnectedDevice(device)
        store.markDeviceRegistered()

        store.updateLastConnectedDevice(nil)

        #expect(store.lastConnectedDeviceId == nil)
        #expect(store.isDeviceRegistered)
    }

    @Test
    func forgetDeviceClearsFlag() {
        resetKeys()
        let store = DeviceRegistrationStore()
        store.markDeviceRegistered()
        #expect(store.isDeviceRegistered)

        store.forgetDevice()

        #expect(!store.isDeviceRegistered)
        #expect(!UserDefaults.standard.bool(forKey: "hasRegisteredDevice"))
    }

    private func resetKeys() {
        UserDefaults.standard.removeObject(forKey: "lastConnectedDeviceId")
        UserDefaults.standard.removeObject(forKey: "hasRegisteredDevice")
    }
}
