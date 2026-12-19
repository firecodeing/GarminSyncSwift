//
//  ScanViewModelTests.swift
//  GarminSyncIosTests
//
//  Created by buildmachine on 19/12/25.
//

import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct ScanViewModelTests {
    @Test
    func startForwardsToUseCase() {
        let (sut, scanUseCase, _) = makeViewModel()

        sut.start()

        #expect(scanUseCase.startCallCount == 1)
    }

    @Test
    func startScanningForwardsToUseCase() {
        let (sut, scanUseCase, _) = makeViewModel()

        sut.startScanning()

        #expect(scanUseCase.startScanningCallCount == 1)
    }

    @Test
    func stopScanningForwardsToUseCase() {
        let (sut, scanUseCase, _) = makeViewModel()

        sut.stopScanning()

        #expect(scanUseCase.stopScanningCallCount == 1)
    }

    @Test
    func connectForwardsToUseCase() {
        let (sut, _, connectUseCase) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "vívoactive 5", rssi: -50)

        sut.connect(to: device)

        #expect(connectUseCase.connectCallCount == 1)
        #expect(connectUseCase.connectedTo == device)
    }

    @Test
    func bluetoothStateUpdatesFromUseCase() {
        let (sut, scanUseCase, _) = makeViewModel()

        scanUseCase.bluetoothStateSubject.send(.poweredOn)

        #expect(sut.bluetoothState == .poweredOn)
    }

    @Test
    func isScanningUpdatesFromUseCase() {
        let (sut, scanUseCase, _) = makeViewModel()

        scanUseCase.isScanningSubject.send(true)

        #expect(sut.isScanning)
    }

    @Test
    func discoveredDevicesUpdatesFromUseCase() {
        let (sut, scanUseCase, _) = makeViewModel()
        let devices = [GarminDevice(id: UUID(), name: "vívoactive 5", rssi: -50)]

        scanUseCase.discoveredDevicesSubject.send(devices)

        #expect(sut.discoveredDevices == devices)
    }

    @Test
    func errorMessageUpdatesFromUseCaseAndDismissClears() {
        let (sut, _, connectUseCase) = makeViewModel()

        connectUseCase.errorMessageSubject.send("Connection failed")
        #expect(sut.errorMessage == "Connection failed")

        sut.dismissError()
        #expect(sut.errorMessage == nil)
    }

    private func makeViewModel() -> (ScanViewModel, StubScanForGarminDevicesUseCase, StubConnectGarminDeviceUseCase) {
        let scanUseCase = StubScanForGarminDevicesUseCase()
        let connectUseCase = StubConnectGarminDeviceUseCase()
        let sut = ScanViewModel(scanUseCase: scanUseCase, connectUseCase: connectUseCase)
        return (sut, scanUseCase, connectUseCase)
    }
}
