import Foundation
import Persistence
import SQLiteData
import Testing
@testable import Data
@testable import Domain

struct DeviceRegistrationStoreTests {
    private func makeStore() throws -> (DeviceRegistrationStore, DatabaseQueue) {
        let queue = try PersistenceDatabase.makeQueue()
        return (DeviceRegistrationStore(database: queue), queue)
    }

    @Test
    func markDeviceRegisteredPersistsFlag() async throws {
        let (store, _) = try makeStore()

        await store.markDeviceRegistered()

        #expect(store.isDeviceRegistered)
    }

    @Test
    func registrationStateSurvivesStoreRecreation() async throws {
        let queue = try PersistenceDatabase.makeQueue()
        let firstStore = DeviceRegistrationStore(database: queue)
        await firstStore.markDeviceRegistered()
        let device = GarminDevice(id: UUID(), name: "Test Device")
        await firstStore.updateLastConnectedDevice(device)

        // Recreating the store against the same database restores the state.
        let secondStore = DeviceRegistrationStore(database: queue)

        #expect(secondStore.isDeviceRegistered)
        #expect(secondStore.lastConnectedDeviceId == device.id)
    }

    @Test
    func lastConnectedDeviceIdClearsOnNil() async throws {
        let (store, queue) = try makeStore()
        let device = GarminDevice(id: UUID(), name: "Test Device")
        await store.updateLastConnectedDevice(device)
        #expect(store.lastConnectedDeviceId == device.id)

        await store.updateLastConnectedDevice(nil)

        #expect(store.lastConnectedDeviceId == nil)
        // The write went through to the row: a fresh store against the same
        // database sees the cleared value.
        let freshStore = DeviceRegistrationStore(database: queue)
        #expect(freshStore.lastConnectedDeviceId == nil)
    }

    @Test
    func lastConnectedDeviceIdSurvivesRegistrationFlag() async throws {
        let (store, _) = try makeStore()
        let device = GarminDevice(id: UUID(), name: "Test Device")
        await store.updateLastConnectedDevice(device)
        await store.markDeviceRegistered()

        await store.updateLastConnectedDevice(nil)

        #expect(store.lastConnectedDeviceId == nil)
        #expect(store.isDeviceRegistered)
    }

    @Test
    func forgetDeviceClearsCacheAndRow() async throws {
        let (store, queue) = try makeStore()
        let device = GarminDevice(id: UUID(), name: "Test Device")
        await store.updateLastConnectedDevice(device)
        await store.markDeviceRegistered()
        #expect(store.isDeviceRegistered)

        await store.forgetDevice()

        #expect(!store.isDeviceRegistered)
        #expect(store.lastConnectedDeviceId == nil)
        let freshStore = DeviceRegistrationStore(database: queue)
        #expect(!freshStore.isDeviceRegistered)
        #expect(freshStore.lastConnectedDeviceId == nil)
        // The single row itself is gone.
        #expect(try Self.rowCount(in: queue) == 0)
    }

    /// Synchronous helper so the queue's synchronous `read` overload is used
    /// (GRDB also offers an async overload that async contexts prefer).
    private static func rowCount(in queue: DatabaseQueue) throws -> Int {
        try queue.read { db in try DeviceRegistration.all.fetchAll(db).count }
    }

    @Test
    func lastConnectedDeviceIdStreamEmitsStoredIdAtInit() async throws {
        let queue = try PersistenceDatabase.makeQueue()
        let deviceId = UUID()
        let firstStore = DeviceRegistrationStore(database: queue)
        firstStore.lastConnectedDeviceId = deviceId

        let secondStore = DeviceRegistrationStore(database: queue)
        let collector = StreamCollector<UUID?>()
        _ = startCollecting(secondStore.lastConnectedDeviceIdStream, into: collector)
        #expect(await waitUntil { collector.count == 1 })
        #expect(collector.values == [deviceId])
    }

    @Test
    func lastConnectedDeviceIdSetterUpdatesStream() async throws {
        let (store, _) = try makeStore()

        let collector = StreamCollector<UUID?>()
        _ = startCollecting(store.lastConnectedDeviceIdStream, into: collector)
        // The stream replays the current value (nil) on subscription.
        #expect(await waitUntil { collector.count == 1 })

        let deviceId = UUID()
        store.lastConnectedDeviceId = deviceId

        #expect(await waitUntil { collector.count == 2 })
        #expect(collector.values == [nil, deviceId])
    }

    @Test
    func forgetDeviceClearsLastConnectedDeviceIdAndStream() async throws {
        let (store, _) = try makeStore()
        let deviceId = UUID()
        await store.updateLastConnectedDevice(GarminDevice(id: deviceId, name: "Test Device"))
        await store.markDeviceRegistered()

        let collector = StreamCollector<UUID?>()
        _ = startCollecting(store.lastConnectedDeviceIdStream, into: collector)
        // The stream replays the current value (the stored id).
        #expect(await waitUntil { collector.count == 1 })

        await store.forgetDevice()

        #expect(store.lastConnectedDeviceId == nil)
        #expect(store.isDeviceRegistered == false)
        #expect(await waitUntil { collector.count == 2 })
        #expect(collector.values == [deviceId, nil])
    }
}
