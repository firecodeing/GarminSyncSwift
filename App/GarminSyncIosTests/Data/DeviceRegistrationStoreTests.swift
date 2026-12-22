import Combine
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct DeviceRegistrationStoreTests {
    @Test
    func markDeviceRegisteredPersistsFlag() throws {
        let suiteName = "com.garminsync.GarminSyncIosTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = DeviceRegistrationStore(defaults: defaults)

        store.markDeviceRegistered()

        #expect(store.isDeviceRegistered)
        #expect(defaults.bool(forKey: "hasRegisteredDevice"))
    }

    @Test
    func registrationFlagSurvivesDisconnect() throws {
        let suiteName = "com.garminsync.GarminSyncIosTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = DeviceRegistrationStore(defaults: defaults)
        store.markDeviceRegistered()

        store.updateLastConnectedDevice(nil)

        #expect(store.isDeviceRegistered)
        #expect(defaults.bool(forKey: "hasRegisteredDevice"))
    }

    @Test
    func registrationFlagPersistsAcrossStoreInstances() throws {
        let suiteName = "com.garminsync.GarminSyncIosTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let firstStore = DeviceRegistrationStore(defaults: defaults)
        firstStore.markDeviceRegistered()

        let secondStore = DeviceRegistrationStore(defaults: defaults)

        #expect(secondStore.isDeviceRegistered)
    }

    @Test
    func lastConnectedDeviceIdClearsOnNil() throws {
        let suiteName = "com.garminsync.GarminSyncIosTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = DeviceRegistrationStore(defaults: defaults)
        let device = GarminDevice(id: UUID(), name: "Test Device")
        store.updateLastConnectedDevice(device)
        #expect(store.lastConnectedDeviceId == device.id)

        store.updateLastConnectedDevice(nil)

        #expect(store.lastConnectedDeviceId == nil)
        #expect(defaults.string(forKey: "lastConnectedDeviceId") == nil)
    }

    @Test
    func lastConnectedDeviceIdPersistsAcrossStoreInstances() throws {
        let suiteName = "com.garminsync.GarminSyncIosTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let firstStore = DeviceRegistrationStore(defaults: defaults)
        let device = GarminDevice(id: UUID(), name: "Test Device")
        firstStore.updateLastConnectedDevice(device)

        let secondStore = DeviceRegistrationStore(defaults: defaults)

        #expect(secondStore.lastConnectedDeviceId == device.id)
        #expect(defaults.string(forKey: "lastConnectedDeviceId") == device.id.uuidString)
    }

    @Test
    func lastConnectedDeviceIdSurvivesRegistrationFlag() throws {
        let suiteName = "com.garminsync.GarminSyncIosTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = DeviceRegistrationStore(defaults: defaults)
        let device = GarminDevice(id: UUID(), name: "Test Device")
        store.updateLastConnectedDevice(device)
        store.markDeviceRegistered()

        store.updateLastConnectedDevice(nil)

        #expect(store.lastConnectedDeviceId == nil)
        #expect(store.isDeviceRegistered)
    }

    @Test
    func forgetDeviceClearsFlag() throws {
        let suiteName = "com.garminsync.GarminSyncIosTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = DeviceRegistrationStore(defaults: defaults)
        store.markDeviceRegistered()
        #expect(store.isDeviceRegistered)

        store.forgetDevice()

        #expect(!store.isDeviceRegistered)
        #expect(!defaults.bool(forKey: "hasRegisteredDevice"))
    }

    @Test
    func lastConnectedDeviceIdPublisherEmitsStoredIdAtInit() throws {
        let suiteName = "com.garminsync.GarminSyncIosTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let deviceId = UUID()
        defaults.set(deviceId.uuidString, forKey: "lastConnectedDeviceId")
        let store = DeviceRegistrationStore(defaults: defaults)

        var received: [UUID?] = []
        withExtendedLifetime(store.lastConnectedDeviceIdPublisher.sink { received.append($0) }) {
            #expect(received == [deviceId])
        }
    }

    @Test
    func lastConnectedDeviceIdSetterUpdatesPublisher() throws {
        let suiteName = "com.garminsync.GarminSyncIosTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = DeviceRegistrationStore(defaults: defaults)

        var received: [UUID?] = []
        withExtendedLifetime(store.lastConnectedDeviceIdPublisher.sink { received.append($0) }) {
            let deviceId = UUID()
            store.lastConnectedDeviceId = deviceId

            #expect(received == [nil, deviceId])
        }
    }

    @Test
    func forgetDeviceClearsLastConnectedDeviceIdAndPublisher() throws {
        let suiteName = "com.garminsync.GarminSyncIosTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = DeviceRegistrationStore(defaults: defaults)
        let deviceId = UUID()
        store.updateLastConnectedDevice(GarminDevice(id: deviceId, name: "Test Device"))
        store.markDeviceRegistered()

        var received: [UUID?] = []
        withExtendedLifetime(store.lastConnectedDeviceIdPublisher.sink { received.append($0) }) {
            store.forgetDevice()

            #expect(store.lastConnectedDeviceId == nil)
            #expect(store.isDeviceRegistered == false)
            #expect(defaults.string(forKey: "lastConnectedDeviceId") == nil)
            #expect(received == [deviceId, nil])
        }
    }
}
