import Foundation
import Testing
@testable import Data
@testable import Domain

struct DeviceRegistrationStoreTests {
    @Test
    func markDeviceRegisteredPersistsFlag() async throws {
        let suiteName = "com.garminsync.GarminSyncIosTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = DeviceRegistrationStore(defaults: defaults)

        await store.markDeviceRegistered()

        #expect(store.isDeviceRegistered)
        #expect(defaults.bool(forKey: "hasRegisteredDevice"))
    }

    @Test
    func registrationFlagSurvivesDisconnect() async throws {
        let suiteName = "com.garminsync.GarminSyncIosTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = DeviceRegistrationStore(defaults: defaults)
        await store.markDeviceRegistered()

        await store.updateLastConnectedDevice(nil)

        #expect(store.isDeviceRegistered)
        #expect(defaults.bool(forKey: "hasRegisteredDevice"))
    }

    @Test
    func registrationFlagPersistsAcrossStoreInstances() async throws {
        let suiteName = "com.garminsync.GarminSyncIosTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let firstStore = DeviceRegistrationStore(defaults: defaults)
        await firstStore.markDeviceRegistered()

        let secondStore = DeviceRegistrationStore(defaults: defaults)

        #expect(secondStore.isDeviceRegistered)
    }

    @Test
    func lastConnectedDeviceIdClearsOnNil() async throws {
        let suiteName = "com.garminsync.GarminSyncIosTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = DeviceRegistrationStore(defaults: defaults)
        let device = GarminDevice(id: UUID(), name: "Test Device")
        await store.updateLastConnectedDevice(device)
        #expect(store.lastConnectedDeviceId == device.id)

        await store.updateLastConnectedDevice(nil)

        #expect(store.lastConnectedDeviceId == nil)
        #expect(defaults.string(forKey: "lastConnectedDeviceId") == nil)
    }

    @Test
    func lastConnectedDeviceIdPersistsAcrossStoreInstances() async throws {
        let suiteName = "com.garminsync.GarminSyncIosTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let firstStore = DeviceRegistrationStore(defaults: defaults)
        let device = GarminDevice(id: UUID(), name: "Test Device")
        await firstStore.updateLastConnectedDevice(device)

        let secondStore = DeviceRegistrationStore(defaults: defaults)

        #expect(secondStore.lastConnectedDeviceId == device.id)
        #expect(defaults.string(forKey: "lastConnectedDeviceId") == device.id.uuidString)
    }

    @Test
    func lastConnectedDeviceIdSurvivesRegistrationFlag() async throws {
        let suiteName = "com.garminsync.GarminSyncIosTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = DeviceRegistrationStore(defaults: defaults)
        let device = GarminDevice(id: UUID(), name: "Test Device")
        await store.updateLastConnectedDevice(device)
        await store.markDeviceRegistered()

        await store.updateLastConnectedDevice(nil)

        #expect(store.lastConnectedDeviceId == nil)
        #expect(store.isDeviceRegistered)
    }

    @Test
    func forgetDeviceClearsFlag() async throws {
        let suiteName = "com.garminsync.GarminSyncIosTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = DeviceRegistrationStore(defaults: defaults)
        await store.markDeviceRegistered()
        #expect(store.isDeviceRegistered)

        await store.forgetDevice()

        #expect(!store.isDeviceRegistered)
        #expect(!defaults.bool(forKey: "hasRegisteredDevice"))
    }

    @Test
    func lastConnectedDeviceIdStreamEmitsStoredIdAtInit() async throws {
        let suiteName = "com.garminsync.GarminSyncIosTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let deviceId = UUID()
        defaults.set(deviceId.uuidString, forKey: "lastConnectedDeviceId")
        let store = DeviceRegistrationStore(defaults: defaults)

        let collector = StreamCollector<UUID?>()
        _ = startCollecting(store.lastConnectedDeviceIdStream, into: collector)
        #expect(await waitUntil { collector.count == 1 })
        #expect(collector.values == [deviceId])
    }

    @Test
    func lastConnectedDeviceIdSetterUpdatesStream() async throws {
        let suiteName = "com.garminsync.GarminSyncIosTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = DeviceRegistrationStore(defaults: defaults)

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
        let suiteName = "com.garminsync.GarminSyncIosTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = DeviceRegistrationStore(defaults: defaults)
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
        #expect(defaults.string(forKey: "lastConnectedDeviceId") == nil)
        #expect(await waitUntil { collector.count == 2 })
        #expect(collector.values == [deviceId, nil])
    }
}
