//
//  ConnectGarminDeviceTests.swift
//  GarminSyncIosTests
//
//  Created by buildmachine on 19/12/25.
//

import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct ConnectGarminDeviceTests {
    @Test
    func connectForwardsToRepository() {
        let repository = StubGarminDeviceRepository()
        let sut = ConnectGarminDevice(repository: repository)
        let device = GarminDevice(id: UUID(), name: "vívoactive 5", rssi: -50)

        sut.connect(to: device)

        #expect(repository.connectCallCount == 1)
        #expect(repository.connectedTo == device)
    }

    @Test
    func disconnectForwardsToRepository() {
        let repository = StubGarminDeviceRepository()
        let sut = ConnectGarminDevice(repository: repository)

        sut.disconnect()

        #expect(repository.disconnectedCallCount == 1)
    }

    @Test
    func connectionStateForwardsRepositoryUpdates() {
        let repository = StubGarminDeviceRepository()
        let sut = ConnectGarminDevice(repository: repository)
        var received: [GarminConnectionState] = []
        let cancellable = sut.connectionState.sink { received.append($0) }

        repository.connectionStateSubject.send(.connecting)
        repository.connectionStateSubject.send(.connected)

        #expect(received == [.connecting, .connected])
        withExtendedLifetime(cancellable) {}
    }

    @Test
    func errorMessageForwardsRepositoryUpdates() {
        let repository = StubGarminDeviceRepository()
        let sut = ConnectGarminDevice(repository: repository)
        var received: String?
        let cancellable = sut.errorMessage.sink { received = $0 }

        repository.errorMessageSubject.send("Connection failed")

        #expect(received == "Connection failed")
        withExtendedLifetime(cancellable) {}
    }
}
