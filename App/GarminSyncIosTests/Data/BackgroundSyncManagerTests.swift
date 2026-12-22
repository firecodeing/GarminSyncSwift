import BackgroundTasks
import BLEKit
import Combine
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct BackgroundSyncManagerTests {
    @Test
    func lastConnectedDeviceIdStoresValue() {
        let repository = BLEGarminRepository(createCentral: false)
        let scheduler = BackgroundTaskSchedulerProtocolMock()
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
        let scheduler = BackgroundTaskSchedulerProtocolMock()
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
        let scheduler = BackgroundTaskSchedulerProtocolMock()
        let store = DeviceRegistrationRepositoryMock()
        let manager = BackgroundSyncManager(
            repository: repository,
            store: store,
            scheduler: scheduler
        )

        #expect(manager.lastConnectedDeviceId == nil)
    }

    @Test
    func bluetoothPoweredOffKeepsPersistedId() {
        let repository = BLEGarminRepository(createCentral: false)
        let scheduler = BackgroundTaskSchedulerProtocolMock()
        let store = DeviceRegistrationRepositoryMock()
        let manager = BackgroundSyncManager(
            repository: repository,
            store: store,
            scheduler: scheduler
        )
        let deviceId = UUID()
        manager.lastConnectedDeviceId = deviceId
        let central = GarminBLECentral(delegate: nil, onGFDIPacket: { _ in })

        repository.garminCentral(central, didUpdateState: .poweredOff)

        #expect(manager.lastConnectedDeviceId == deviceId)
    }

    @Test
    func connectionMarksDeviceRegisteredAndDisconnectKeepsPersistedId() {
        let repository = GarminDeviceRepositoryMock()
        let connectedDeviceSubject = PassthroughSubject<GarminDevice?, Never>()
        repository.underlyingConnectedDevice = connectedDeviceSubject.eraseToAnyPublisher()
        let store = DeviceRegistrationRepositoryMock()
        let scheduler = BackgroundTaskSchedulerProtocolMock()
        let manager = BackgroundSyncManager(repository: repository, store: store, scheduler: scheduler)
        let device = GarminDevice(id: UUID(), name: "Test Device")
        store.underlyingIsDeviceRegistered = false
        store.markDeviceRegisteredVoidClosure = { store.underlyingIsDeviceRegistered = true }
        store.updateLastConnectedDeviceDeviceGarminDeviceVoidClosure = { device in
            store.lastConnectedDeviceId = device?.id
        }

        connectedDeviceSubject.send(device)

        #expect(manager.lastConnectedDeviceId == device.id)
        #expect(store.isDeviceRegistered)
        #expect(store.markDeviceRegisteredVoidCallsCount == 1)

        // A nil emission (disconnect or app launch) no longer erases the
        // stored id and no longer re-marks the registration.
        connectedDeviceSubject.send(nil)

        #expect(manager.lastConnectedDeviceId == device.id)
        #expect(store.isDeviceRegistered)
        #expect(store.markDeviceRegisteredVoidCallsCount == 1)
    }

    @Test
    func initRegistersTaskHandler() {
        let repository = BLEGarminRepository(createCentral: false)
        let scheduler = BackgroundTaskSchedulerProtocolMock()
        _ = BackgroundSyncManager(
            repository: repository,
            store: DeviceRegistrationRepositoryMock(),
            scheduler: scheduler
        )

        let invocations = scheduler
            // swiftlint:disable:next line_length
            .registerForTaskWithIdentifierIdentifierStringUsingQueueDispatchQueueLaunchHandlerHandlerEscapingBGTaskVoidVoidReceivedInvocations
        #expect(invocations.contains { $0.identifier == BackgroundSyncManager.taskIdentifier })
    }

    @Test
    func scheduleBackgroundSyncSubmitsRequest() throws {
        let repository = BLEGarminRepository(createCentral: false)
        let scheduler = BackgroundTaskSchedulerProtocolMock()
        let manager = BackgroundSyncManager(
            repository: repository,
            store: DeviceRegistrationRepositoryMock(),
            scheduler: scheduler
        )

        manager.scheduleBackgroundSync()

        let submitted = scheduler.submitTaskRequestBGTaskRequestVoidReceivedInvocations
        #expect(submitted.count == 1)
        #expect(submitted.first?.identifier == BackgroundSyncManager.taskIdentifier)
    }

    @Test
    func cancelBackgroundSyncCancelsTask() {
        let repository = BLEGarminRepository(createCentral: false)
        let scheduler = BackgroundTaskSchedulerProtocolMock()
        let manager = BackgroundSyncManager(
            repository: repository,
            store: DeviceRegistrationRepositoryMock(),
            scheduler: scheduler
        )

        manager.cancelBackgroundSync()

        let cancelled = scheduler.cancelTaskRequestWithIdentifierIdentifierStringVoidReceivedInvocations
        #expect(cancelled.contains(BackgroundSyncManager.taskIdentifier))
    }
}
