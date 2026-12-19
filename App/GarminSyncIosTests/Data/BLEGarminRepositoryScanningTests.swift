import BLEKit
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct BLEGarminRepositoryScanningTests {
    @Test
    func didUpdateStatePoweredOffUpdatesBluetoothState() {
        let repository = BLEGarminRepository(createCentral: false)
        var states: [BluetoothState] = []
        let cancellable = repository.bluetoothState.sink { states.append($0) }

        repository.garminCentral(BLEGarminRepositoryTestHelpers.makeCentral(), didUpdateState: .poweredOff)

        #expect(states.last == .poweredOff)
        withExtendedLifetime(cancellable) {}
    }

    @Test
    func didUpdateStatePoweredOnUpdatesBluetoothState() {
        let repository = BLEGarminRepository(createCentral: false)
        var states: [BluetoothState] = []
        let cancellable = repository.bluetoothState.sink { states.append($0) }

        repository.garminCentral(BLEGarminRepositoryTestHelpers.makeCentral(), didUpdateState: .poweredOn)

        #expect(states.last == .poweredOn)
        withExtendedLifetime(cancellable) {}
    }

    @Test
    func startScanningWhenBluetoothOffDoesNothing() {
        let repository = BLEGarminRepository(createCentral: false)
        var scanning: [Bool] = []
        let cancellable = repository.isScanning.sink { scanning.append($0) }

        repository.startScanning()

        #expect(scanning.last == false)
        withExtendedLifetime(cancellable) {}
    }

    @Test
    func startAndStopScanningWhenPoweredOn() {
        let repository = BLEGarminRepository(createCentral: false)
        repository.garminCentral(
            BLEGarminRepositoryTestHelpers.makeCentral(),
            didUpdateState: .poweredOn
        )
        var scanning: [Bool] = []
        let cancellable = repository.isScanning.sink { scanning.append($0) }

        repository.startScanning()
        #expect(scanning.last == true)

        repository.stopScanning()
        #expect(scanning.last == false)
        withExtendedLifetime(cancellable) {}
    }
}
