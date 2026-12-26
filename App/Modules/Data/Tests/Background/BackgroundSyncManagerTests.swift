import BackgroundTasks
import Foundation
import GarminCore
import Testing
@testable import Data
@testable import Domain

struct BackgroundSyncManagerTests {
    @Test
    func lastConnectedDeviceIdStoresValue() throws {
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
    func lastConnectedDeviceIdCanBeCleared() throws {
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
    func lastConnectedDeviceIdReturnsNilWhenNotSet() throws {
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
    func bluetoothPoweredOffKeepsPersistedId() throws {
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
    func connectionMarksDeviceRegisteredAndDisconnectKeepsPersistedId() async throws {
        let repository = GarminDeviceRepositoryMock()
        let connectedDevice = TestStreamSource<GarminDevice?>()
        let connectionState = TestStreamSource<GarminConnectionState>()
        repository.underlyingConnectedDevice = connectedDevice.stream
        repository.underlyingConnectionState = connectionState.stream
        let store = DeviceRegistrationRepositoryMock()
        let scheduler = BackgroundTaskSchedulerProtocolMock()
        let manager = BackgroundSyncManager(repository: repository, store: store, scheduler: scheduler)
        // The manager subscribes to the connection streams in its init tasks.
        #expect(await connectedDevice.waitForSubscription())
        #expect(await connectionState.waitForSubscription())
        let device = GarminDevice(id: UUID(), name: "Test Device")
        store.underlyingIsDeviceRegistered = false
        store.markDeviceRegisteredVoidClosure = { store.underlyingIsDeviceRegistered = true }
        store.updateLastConnectedDeviceDeviceGarminDeviceVoidClosure = { device in
            store.lastConnectedDeviceId = device?.id
        }

        // The BLE link comes up: the persisted identity updates, while the
        // registration flag waits for the fully established connection.
        connectedDevice.yield(device)
        #expect(await waitUntil { manager.lastConnectedDeviceId == device.id })
        #expect(store.markDeviceRegisteredVoidCallsCount == 0)

        // The GFDI-ready connected state marks the device registered.
        connectionState.yield(.connected)
        #expect(await waitUntil { store.markDeviceRegisteredVoidCallsCount == 1 })
        #expect(manager.lastConnectedDeviceId == device.id)
        #expect(store.isDeviceRegistered)
        #expect(store.markDeviceRegisteredVoidCallsCount == 1)

        // A nil emission (disconnect or app launch) no longer erases the
        // stored id and no longer re-marks the registration.
        connectedDevice.yield(nil)
        try? await Task.sleep(for: .milliseconds(100))

        #expect(manager.lastConnectedDeviceId == device.id)
        #expect(store.isDeviceRegistered)
        #expect(store.markDeviceRegisteredVoidCallsCount == 1)
    }

    @Test
    func initRegistersTaskHandler() throws {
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
    func cancelBackgroundSyncCancelsTask() throws {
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
