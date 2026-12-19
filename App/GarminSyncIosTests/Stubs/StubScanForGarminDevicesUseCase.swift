//
//  StubScanForGarminDevicesUseCase.swift
//  GarminSyncIosTests
//
//  Created by buildmachine on 19/12/25.
//

import Combine
@testable import GarminSyncIos

@MainActor
final class StubScanForGarminDevicesUseCase: ScanForGarminDevicesUseCase {
    var startCallCount = 0
    var startScanningCallCount = 0
    var stopScanningCallCount = 0

    let bluetoothStateSubject = PassthroughSubject<BluetoothState, Never>()
    let isScanningSubject = PassthroughSubject<Bool, Never>()
    let discoveredDevicesSubject = PassthroughSubject<[GarminDevice], Never>()

    var bluetoothState: AnyPublisher<BluetoothState, Never> {
        bluetoothStateSubject.eraseToAnyPublisher()
    }

    var isScanning: AnyPublisher<Bool, Never> {
        isScanningSubject.eraseToAnyPublisher()
    }

    var discoveredDevices: AnyPublisher<[GarminDevice], Never> {
        discoveredDevicesSubject.eraseToAnyPublisher()
    }

    func start() {
        startCallCount += 1
    }

    func startScanning() {
        startScanningCallCount += 1
    }

    func stopScanning() {
        stopScanningCallCount += 1
    }
}
