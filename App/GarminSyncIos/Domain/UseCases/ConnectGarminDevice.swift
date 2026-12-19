//
//  ConnectGarminDevice.swift
//  GarminSyncIos
//
//  Created by buildmachine on 19/12/25.
//

import Combine

@MainActor
protocol ConnectGarminDeviceUseCase {
    var connectionState: AnyPublisher<GarminConnectionState, Never> { get }
    var connectedDevice: AnyPublisher<GarminDevice?, Never> { get }
    var errorMessage: AnyPublisher<String?, Never> { get }

    func connect(to device: GarminDevice)
    func disconnect()
}

@MainActor
struct ConnectGarminDevice: ConnectGarminDeviceUseCase {
    private let repository: GarminDeviceRepository

    init(repository: GarminDeviceRepository) {
        self.repository = repository
    }

    var connectionState: AnyPublisher<GarminConnectionState, Never> { repository.connectionState }
    var connectedDevice: AnyPublisher<GarminDevice?, Never> { repository.connectedDevice }
    var errorMessage: AnyPublisher<String?, Never> { repository.errorMessage }

    func connect(to device: GarminDevice) {
        repository.connect(to: device)
    }

    func disconnect() {
        repository.disconnect()
    }
}
