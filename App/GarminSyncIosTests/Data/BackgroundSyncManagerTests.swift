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
        let scheduler = MockBackgroundTaskScheduler()
        let manager = BackgroundSyncManager(
            repository: repository,
            store: DeviceRegistrationStore(),
            scheduler: scheduler
        )
        let deviceId = UUID()

        manager.lastConnectedDeviceId = deviceId

        #expect(manager.lastConnectedDeviceId == deviceId)
        #expect(UserDefaults.standard.string(forKey: "lastConnectedDeviceId") == deviceId.uuidString)
    }

    @Test
    func lastConnectedDeviceIdCanBeCleared() {
        let repository = BLEGarminRepository(createCentral: false)
        let scheduler = MockBackgroundTaskScheduler()
        let manager = BackgroundSyncManager(
            repository: repository,
            store: DeviceRegistrationStore(),
            scheduler: scheduler
        )
        manager.lastConnectedDeviceId = UUID()

        manager.lastConnectedDeviceId = nil

        #expect(manager.lastConnectedDeviceId == nil)
        #expect(UserDefaults.standard.string(forKey: "lastConnectedDeviceId") == nil)
    }

    @Test
    func lastConnectedDeviceIdReturnsNilWhenNotSet() {
        UserDefaults.standard.removeObject(forKey: "lastConnectedDeviceId")
        let repository = BLEGarminRepository(createCentral: false)
        let scheduler = MockBackgroundTaskScheduler()
        let manager = BackgroundSyncManager(
            repository: repository,
            store: DeviceRegistrationStore(),
            scheduler: scheduler
        )

        #expect(manager.lastConnectedDeviceId == nil)
    }

    @Test
    func bluetoothPoweredOffClearsPersistedId() {
        let repository = BLEGarminRepository(createCentral: false)
        let scheduler = MockBackgroundTaskScheduler()
        let manager = BackgroundSyncManager(
            repository: repository,
            store: DeviceRegistrationStore(),
            scheduler: scheduler
        )
        manager.lastConnectedDeviceId = UUID()
        let central = GarminBLECentral(delegate: nil, onGFDIPacket: { _ in })

        repository.garminCentral(central, didUpdateState: .poweredOff)

        #expect(manager.lastConnectedDeviceId == nil)
    }

    @Test
    func connectionMarksDeviceRegisteredAndDisconnectKeepsFlag() {
        UserDefaults.standard.removeObject(forKey: "lastConnectedDeviceId")
        UserDefaults.standard.removeObject(forKey: "hasRegisteredDevice")
        let repository = StubGarminDeviceRepository()
        let store = DeviceRegistrationStore()
        let scheduler = MockBackgroundTaskScheduler()
        let manager = BackgroundSyncManager(repository: repository, store: store, scheduler: scheduler)
        let device = GarminDevice(id: UUID(), name: "vívoactive 5")

        repository.connectedDeviceSubject.send(device)

        #expect(manager.lastConnectedDeviceId == device.id)
        #expect(store.isDeviceRegistered)
        #expect(UserDefaults.standard.bool(forKey: "hasRegisteredDevice"))

        repository.connectedDeviceSubject.send(nil)

        #expect(manager.lastConnectedDeviceId == nil)
        #expect(store.isDeviceRegistered)
        #expect(UserDefaults.standard.bool(forKey: "hasRegisteredDevice"))
    }

    @Test
    func initRegistersTaskHandler() {
        let repository = BLEGarminRepository(createCentral: false)
        let scheduler = MockBackgroundTaskScheduler()
        _ = BackgroundSyncManager(
            repository: repository,
            store: DeviceRegistrationStore(),
            scheduler: scheduler
        )

        #expect(scheduler.registeredHandlers[BackgroundSyncManager.taskIdentifier] != nil)
    }

    @Test
    func scheduleBackgroundSyncSubmitsRequest() throws {
        let repository = BLEGarminRepository(createCentral: false)
        let scheduler = MockBackgroundTaskScheduler()
        let manager = BackgroundSyncManager(
            repository: repository,
            store: DeviceRegistrationStore(),
            scheduler: scheduler
        )

        manager.scheduleBackgroundSync()

        #expect(scheduler.submittedRequests.count == 1)
        #expect(scheduler.submittedRequests.first?.identifier == BackgroundSyncManager.taskIdentifier)
    }

    @Test
    func cancelBackgroundSyncCancelsTask() {
        let repository = BLEGarminRepository(createCentral: false)
        let scheduler = MockBackgroundTaskScheduler()
        let manager = BackgroundSyncManager(
            repository: repository,
            store: DeviceRegistrationStore(),
            scheduler: scheduler
        )

        manager.cancelBackgroundSync()

        #expect(scheduler.cancelledIdentifiers.contains(BackgroundSyncManager.taskIdentifier))
    }
}
