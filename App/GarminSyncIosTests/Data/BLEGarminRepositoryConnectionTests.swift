import BLEKit
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct BLEGarminRepositoryConnectionTests {
    @Test
    func didUpdateStatePoweredOffResetsConnectionAndSync() {
        let repository = BLEGarminRepository(createCentral: false)
        repository.connect(to: GarminDevice(id: UUID(), name: "vívoactive 5"))
        repository.requestFileList()

        repository.garminCentral(
            BLEGarminRepositoryTestHelpers.makeCentral(),
            didUpdateState: .poweredOff
        )

        var connectionStates: [GarminConnectionState] = []
        let connectionCancellable = repository.connectionState.sink { connectionStates.append($0) }
        var syncStates: [GarminSyncState] = []
        let syncCancellable = repository.syncState.sink { syncStates.append($0) }
        #expect(connectionStates.last == .disconnected)
        #expect(syncStates.last == .idle)
        withExtendedLifetime(connectionCancellable) {}
        withExtendedLifetime(syncCancellable) {}
    }

    @Test
    func didDiscoverAppendsUniqueDevices() {
        let repository = BLEGarminRepository(createCentral: false)
        let id = UUID()
        var devices: [[GarminDevice]] = []
        let cancellable = repository.discoveredDevices.sink { devices.append($0) }
        let discovered = DiscoveredGarminDevice(identifier: id, name: "vívoactive 5", rssi: -50)

        repository.garminCentral(BLEGarminRepositoryTestHelpers.makeCentral(), didDiscover: discovered)
        repository.garminCentral(BLEGarminRepositoryTestHelpers.makeCentral(), didDiscover: discovered)

        #expect(devices.last?.count == 1)
        #expect(devices.last?.first?.id == id)
        withExtendedLifetime(cancellable) {}
    }

    @Test
    func connectSetsConnectingState() {
        let repository = BLEGarminRepository(createCentral: false)
        var states: [GarminConnectionState] = []
        let cancellable = repository.connectionState.sink { states.append($0) }

        repository.connect(to: GarminDevice(id: UUID(), name: "vívoactive 5"))

        #expect(states.last == .connecting)
        withExtendedLifetime(cancellable) {}
    }

    @Test
    func didFailToConnectSetsErrorAndDisconnects() {
        let repository = BLEGarminRepository(createCentral: false)
        var errors: [String?] = []
        let errorCancellable = repository.errorMessage.sink { errors.append($0) }
        var states: [GarminConnectionState] = []
        let stateCancellable = repository.connectionState.sink { states.append($0) }
        let device = DiscoveredGarminDevice(identifier: UUID(), name: "vívoactive 5")

        repository.garminCentral(
            BLEGarminRepositoryTestHelpers.makeCentral(),
            didFailToConnect: device,
            error: nil
        )

        #expect(states.last == .disconnected)
        #expect(errors.last == "Failed to connect to vívoactive 5")
        withExtendedLifetime(errorCancellable) {}
        withExtendedLifetime(stateCancellable) {}
    }

    @Test
    func disconnectResetsConnectionState() {
        let repository = BLEGarminRepository(createCentral: false)
        repository.connect(to: GarminDevice(id: UUID(), name: "vívoactive 5"))

        repository.disconnect()

        var states: [GarminConnectionState] = []
        let cancellable = repository.connectionState.sink { states.append($0) }
        #expect(states.last == .disconnected)
        withExtendedLifetime(cancellable) {}
    }
}
