//
//  DashboardViewModelTests.swift
//  GarminSyncIosTests
//
//  Created by buildmachine on 19/12/25.
//

import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct DashboardViewModelTests {
    @Test
    func disconnectForwardsToUseCase() {
        let (sut, connectUseCase, _) = makeViewModel()

        sut.disconnect()

        #expect(connectUseCase.disconnectCallCount == 1)
    }

    @Test
    func connectionStateUpdatesFromUseCase() {
        let (sut, connectUseCase, _) = makeViewModel()

        connectUseCase.connectionStateSubject.send(.reconnecting)

        #expect(sut.connectionState == .reconnecting)
    }

    @Test
    func connectedDeviceUpdatesFromUseCase() {
        let (sut, connectUseCase, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "vívoactive 5")

        connectUseCase.connectedDeviceSubject.send(device)

        #expect(sut.connectedDevice == device)
    }

    @Test
    func syncStateUpdatesFromUseCase() {
        let (sut, _, fileListUseCase) = makeViewModel()

        fileListUseCase.syncStateSubject.send(.fileListReceived(2))

        #expect(sut.syncState == .fileListReceived(2))
    }

    @Test
    func discoveredFilesUpdatesFromUseCase() {
        let (sut, _, fileListUseCase) = makeViewModel()
        let files = [GarminSyncFile(name: "Monitoring")]

        fileListUseCase.discoveredFilesSubject.send(files)

        #expect(sut.discoveredFiles == files)
    }

    @Test
    func requestFileListOnConnectWhenSyncEnabled() {
        UserDefaults.standard.set(true, forKey: "syncOnConnect")
        defer { UserDefaults.standard.removeObject(forKey: "syncOnConnect") }
        let (sut, connectUseCase, fileListUseCase) = makeViewModel()

        connectUseCase.connectionStateSubject.send(.connected)

        #expect(sut.connectionState == .connected)
        #expect(fileListUseCase.requestFileListCallCount == 1)
    }

    @Test
    func requestFileListOnConnectWhenSyncDisabled() {
        UserDefaults.standard.set(false, forKey: "syncOnConnect")
        defer { UserDefaults.standard.removeObject(forKey: "syncOnConnect") }
        let (_, connectUseCase, fileListUseCase) = makeViewModel()

        connectUseCase.connectionStateSubject.send(.connected)

        #expect(fileListUseCase.requestFileListCallCount == 0)
    }

    @Test
    func noFileListRequestOnOtherConnectionStates() {
        let (_, connectUseCase, fileListUseCase) = makeViewModel()

        connectUseCase.connectionStateSubject.send(.connecting)
        connectUseCase.connectionStateSubject.send(.reconnecting)
        connectUseCase.connectionStateSubject.send(.disconnected)

        #expect(fileListUseCase.requestFileListCallCount == 0)
    }

    private func makeViewModel()
        -> (DashboardViewModel, StubConnectGarminDeviceUseCase, StubRequestGarminFileListUseCase)
    {
        UserDefaults.standard.removeObject(forKey: "syncOnConnect")
        let connectUseCase = StubConnectGarminDeviceUseCase()
        let fileListUseCase = StubRequestGarminFileListUseCase()
        let sut = DashboardViewModel(connectUseCase: connectUseCase, fileListUseCase: fileListUseCase)
        return (sut, connectUseCase, fileListUseCase)
    }
}
