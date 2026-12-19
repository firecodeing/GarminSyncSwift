//
//  ScanForGarminDevicesTests.swift
//  GarminSyncIosTests
//
//  Created by buildmachine on 19/12/25.
//

import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct ScanForGarminDevicesTests {
    @Test
    func startForwardsToRepository() {
        let repository = StubGarminDeviceRepository()
        let sut = ScanForGarminDevices(repository: repository)

        sut.start()

        #expect(repository.startCallCount == 1)
    }

    @Test
    func startScanningForwardsToRepository() {
        let repository = StubGarminDeviceRepository()
        let sut = ScanForGarminDevices(repository: repository)

        sut.startScanning()

        #expect(repository.startScanningCallCount == 1)
    }

    @Test
    func stopScanningForwardsToRepository() {
        let repository = StubGarminDeviceRepository()
        let sut = ScanForGarminDevices(repository: repository)

        sut.stopScanning()

        #expect(repository.stopScanningCallCount == 1)
    }

    @Test
    func discoveredDevicesForwardsRepositoryUpdates() {
        let repository = StubGarminDeviceRepository()
        let sut = ScanForGarminDevices(repository: repository)
        var received: [GarminDevice] = []
        let cancellable = sut.discoveredDevices.sink { received.append(contentsOf: $0) }
        let devices = [GarminDevice(id: UUID(), name: "vívoactive 5", rssi: -50)]

        repository.discoveredDevicesSubject.send(devices)

        #expect(received == devices)
        withExtendedLifetime(cancellable) {}
    }

    @Test
    func isScanningForwardsRepositoryUpdates() {
        let repository = StubGarminDeviceRepository()
        let sut = ScanForGarminDevices(repository: repository)
        var received: [Bool] = []
        let cancellable = sut.isScanning.sink { received.append($0) }

        repository.isScanningSubject.send(true)
        repository.isScanningSubject.send(false)

        #expect(received == [true, false])
        withExtendedLifetime(cancellable) {}
    }
}
