//
//  StubGarminDeviceRepository.swift
//  GarminSyncIosTests
//
//  Created by buildmachine on 19/12/25.
//

import Combine
@testable import GarminSyncIos

@MainActor
final class StubGarminDeviceRepository: GarminDeviceRepository {
    var startCallCount = 0
    var startScanningCallCount = 0
    var stopScanningCallCount = 0
    var connectCallCount = 0
    var disconnectedCallCount = 0
    var connectedTo: GarminDevice?

    let bluetoothStateSubject = PassthroughSubject<BluetoothState, Never>()
    let connectionStateSubject = PassthroughSubject<GarminConnectionState, Never>()
    let isScanningSubject = PassthroughSubject<Bool, Never>()
    let discoveredDevicesSubject = PassthroughSubject<[GarminDevice], Never>()
    let connectedDeviceSubject = PassthroughSubject<GarminDevice?, Never>()
    let errorMessageSubject = PassthroughSubject<String?, Never>()

    var bluetoothState: AnyPublisher<BluetoothState, Never> {
        bluetoothStateSubject.eraseToAnyPublisher()
    }

    var connectionState: AnyPublisher<GarminConnectionState, Never> {
        connectionStateSubject.eraseToAnyPublisher()
    }

    var isScanning: AnyPublisher<Bool, Never> {
        isScanningSubject.eraseToAnyPublisher()
    }

    var discoveredDevices: AnyPublisher<[GarminDevice], Never> {
        discoveredDevicesSubject.eraseToAnyPublisher()
    }

    var connectedDevice: AnyPublisher<GarminDevice?, Never> {
        connectedDeviceSubject.eraseToAnyPublisher()
    }

    var errorMessage: AnyPublisher<String?, Never> {
        errorMessageSubject.eraseToAnyPublisher()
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

    func connect(to device: GarminDevice) {
        connectCallCount += 1
        connectedTo = device
    }

    func disconnect() {
        disconnectedCallCount += 1
    }
}
