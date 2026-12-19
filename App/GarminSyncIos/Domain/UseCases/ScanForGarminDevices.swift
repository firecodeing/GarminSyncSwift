//
//  ScanForGarminDevices.swift
//  GarminSyncIos
//
//  Created by buildmachine on 19/12/25.
//

import Combine

@MainActor
protocol ScanForGarminDevicesUseCase {
    var bluetoothState: AnyPublisher<BluetoothState, Never> { get }
    var isScanning: AnyPublisher<Bool, Never> { get }
    var discoveredDevices: AnyPublisher<[GarminDevice], Never> { get }

    func start()
    func startScanning()
    func stopScanning()
}

@MainActor
struct ScanForGarminDevices: ScanForGarminDevicesUseCase {
    private let repository: GarminDeviceRepository

    init(repository: GarminDeviceRepository) {
        self.repository = repository
    }

    var bluetoothState: AnyPublisher<BluetoothState, Never> { repository.bluetoothState }
    var isScanning: AnyPublisher<Bool, Never> { repository.isScanning }
    var discoveredDevices: AnyPublisher<[GarminDevice], Never> { repository.discoveredDevices }

    func start() {
        repository.start()
    }

    func startScanning() {
        repository.startScanning()
    }

    func stopScanning() {
        repository.stopScanning()
    }
}
