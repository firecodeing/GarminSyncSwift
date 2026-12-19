import BackgroundTasks
import BLEKit
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct BackgroundSyncManagerTests {
    @Test
    func lastConnectedDeviceIdPersistsToUserDefaults() {
        let repository = BLEGarminRepository(createCentral: false)
        let manager = BackgroundSyncManager(repository: repository)
        let deviceId = UUID()

        manager.lastConnectedDeviceId = deviceId

        #expect(manager.lastConnectedDeviceId == deviceId)
        #expect(UserDefaults.standard.string(forKey: "lastConnectedDeviceId") == deviceId.uuidString)
    }

    @Test
    func lastConnectedDeviceIdCanBeCleared() {
        let repository = BLEGarminRepository(createCentral: false)
        let manager = BackgroundSyncManager(repository: repository)
        manager.lastConnectedDeviceId = UUID()

        manager.lastConnectedDeviceId = nil

        #expect(manager.lastConnectedDeviceId == nil)
        #expect(UserDefaults.standard.string(forKey: "lastConnectedDeviceId") == nil)
    }

    @Test
    func lastConnectedDeviceIdReturnsNilWhenNotSet() {
        UserDefaults.standard.removeObject(forKey: "lastConnectedDeviceId")
        let repository = BLEGarminRepository(createCentral: false)
        let manager = BackgroundSyncManager(repository: repository)

        #expect(manager.lastConnectedDeviceId == nil)
    }

    @Test
    func bluetoothPoweredOffClearsPersistedId() {
        let repository = BLEGarminRepository(createCentral: false)
        let manager = BackgroundSyncManager(repository: repository)
        manager.lastConnectedDeviceId = UUID()
        let central = GarminBLECentral(delegate: nil, onGFDIPacket: { _ in })

        repository.garminCentral(central, didUpdateState: .poweredOff)

        #expect(manager.lastConnectedDeviceId == nil)
    }
}
