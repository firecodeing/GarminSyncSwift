//
//  GarminDeviceRepository.swift
//  GarminSyncIos
//
//  Created by buildmachine on 19/12/25.
//

import Combine

@MainActor
protocol GarminDeviceRepository: AnyObject {
    var bluetoothState: AnyPublisher<BluetoothState, Never> { get }
    var connectionState: AnyPublisher<GarminConnectionState, Never> { get }
    var isScanning: AnyPublisher<Bool, Never> { get }
    var discoveredDevices: AnyPublisher<[GarminDevice], Never> { get }
    var connectedDevice: AnyPublisher<GarminDevice?, Never> { get }
    var errorMessage: AnyPublisher<String?, Never> { get }

    func start()
    func startScanning()
    func stopScanning()
    func connect(to device: GarminDevice)
    func disconnect()
}
