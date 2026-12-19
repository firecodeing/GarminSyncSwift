//
//  StubConnectGarminDeviceUseCase.swift
//  GarminSyncIosTests
//
//  Created by buildmachine on 19/12/25.
//

import Combine
@testable import GarminSyncIos

@MainActor
final class StubConnectGarminDeviceUseCase: ConnectGarminDeviceUseCase {
    var connectCallCount = 0
    var disconnectCallCount = 0
    var connectedTo: GarminDevice?

    let connectionStateSubject = PassthroughSubject<GarminConnectionState, Never>()
    let connectedDeviceSubject = PassthroughSubject<GarminDevice?, Never>()
    let errorMessageSubject = PassthroughSubject<String?, Never>()

    var connectionState: AnyPublisher<GarminConnectionState, Never> {
        connectionStateSubject.eraseToAnyPublisher()
    }

    var connectedDevice: AnyPublisher<GarminDevice?, Never> {
        connectedDeviceSubject.eraseToAnyPublisher()
    }

    var errorMessage: AnyPublisher<String?, Never> {
        errorMessageSubject.eraseToAnyPublisher()
    }

    func connect(to device: GarminDevice) {
        connectCallCount += 1
        connectedTo = device
    }

    func disconnect() {
        disconnectCallCount += 1
    }
}
