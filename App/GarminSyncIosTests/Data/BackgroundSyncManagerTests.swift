import BackgroundTasks
import BLEKit
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct BackgroundSyncManagerTests {
    @Test
    func lastConnectedDeviceIdStoresValue() {
        let repository = BLEGarminRepository(createCentral: false)
        let scheduler = MockBackgroundTaskScheduler()
        let store = DeviceRegistrationRepositoryMock()
        let manager = BackgroundSyncManager(
            repository: repository,
            store: store,
            scheduler: scheduler
        )
        let deviceId = UUID()

        manager.lastConnectedDeviceId = deviceId

        #expect(manager.lastConnectedDeviceId == deviceId)
        #expect(store.lastConnectedDeviceId == deviceId)
    }

    @Test
    func lastConnectedDeviceIdCanBeCleared() {
        let repository = BLEGarminRepository(createCentral: false)
        let scheduler = MockBackgroundTaskScheduler()
        let store = DeviceRegistrationRepositoryMock()
        let manager = BackgroundSyncManager(
            repository: repository,
            store: store,
            scheduler: scheduler
        )
        manager.lastConnectedDeviceId = UUID()

        manager.lastConnectedDeviceId = nil

        #expect(manager.lastConnectedDeviceId == nil)
        #expect(store.lastConnectedDeviceId == nil)
    }

    @Test
    func lastConnectedDeviceIdReturnsNilWhenNotSet() {
        let repository = BLEGarminRepository(createCentral: false)
        let scheduler = MockBackgroundTaskScheduler()
        let store = DeviceRegistrationRepositoryMock()
        let manager = BackgroundSyncManager(
            repository: repository,
            store: store,
            scheduler: scheduler
        )

        #expect(manager.lastConnectedDeviceId == nil)
    }

    @Test
    func bluetoothPoweredOffClearsPersistedId() {
        let repository = BLEGarminRepository(createCentral: false)
        let scheduler = MockBackgroundTaskScheduler()
        let store = DeviceRegistrationRepositoryMock()
        store.updateLastConnectedDeviceDeviceGarminDeviceVoidClosure = { device in
            store.lastConnectedDeviceId = device?.id
        }
        let manager = BackgroundSyncManager(
            repository: repository,
            store: store,
            scheduler: scheduler
        )
        manager.lastConnectedDeviceId = UUID()
        let central = GarminBLECentral(delegate: nil, onGFDIPacket: { _ in })

        repository.garminCentral(central, didUpdateState: .poweredOff)

        #expect(manager.lastConnectedDeviceId == nil)
    }

    @Test
    func connectionMarksDeviceRegisteredAndDisconnectKeepsFlag() {
        let repository = StubGarminDeviceRepository()
        let store = DeviceRegistrationRepositoryMock()
        let scheduler = MockBackgroundTaskScheduler()
        let manager = BackgroundSyncManager(repository: repository, store: store, scheduler: scheduler)
        let device = GarminDevice(id: UUID(), name: "Test Device")
        store.underlyingIsDeviceRegistered = false
        store.markDeviceRegisteredVoidClosure = { store.underlyingIsDeviceRegistered = true }
        store.updateLastConnectedDeviceDeviceGarminDeviceVoidClosure = { device in
            store.lastConnectedDeviceId = device?.id
        }

        repository.connectedDeviceSubject.send(device)

        #expect(manager.lastConnectedDeviceId == device.id)
        #expect(store.isDeviceRegistered)
        #expect(store.markDeviceRegisteredVoidCallsCount == 1)

        repository.connectedDeviceSubject.send(nil)

        #expect(manager.lastConnectedDeviceId == nil)
        #expect(store.isDeviceRegistered)
    }

    @Test
    func initRegistersTaskHandler() {
        let repository = BLEGarminRepository(createCentral: false)
        let scheduler = MockBackgroundTaskScheduler()
        _ = BackgroundSyncManager(
            repository: repository,
            store: DeviceRegistrationRepositoryMock(),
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
            store: DeviceRegistrationRepositoryMock(),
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
            store: DeviceRegistrationRepositoryMock(),
            scheduler: scheduler
        )

        manager.cancelBackgroundSync()

        #expect(scheduler.cancelledIdentifiers.contains(BackgroundSyncManager.taskIdentifier))
    }
}
