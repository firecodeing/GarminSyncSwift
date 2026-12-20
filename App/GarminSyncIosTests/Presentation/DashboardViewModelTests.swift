import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct DashboardViewModelTests {
    @Test
    func disconnectForwardsToUseCase() {
        let (sut, _, disconnectUseCase, _) = makeViewModel()

        sut.disconnect()

        #expect(disconnectUseCase.executeCallCount == 1)
    }

    @Test
    func connectionStateUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _) = makeViewModel()

        stateUseCase.connectionStateSubject.send(.reconnecting)

        #expect(sut.connectionState == .reconnecting)
    }

    @Test
    func connectedDeviceUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "vívoactive 5")

        stateUseCase.connectedDeviceSubject.send(device)

        #expect(sut.connectedDevice == device)
    }

    @Test
    func syncStateUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _) = makeViewModel()

        stateUseCase.syncStateSubject.send(.fileListReceived(2))

        #expect(sut.syncState == .fileListReceived(2))
    }

    @Test
    func discoveredFilesUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _) = makeViewModel()
        let files = [GarminSyncFile(name: "Monitoring")]

        stateUseCase.discoveredFilesSubject.send(files)

        #expect(sut.discoveredFiles == files)
    }

    @Test
    func batteryLevelUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _) = makeViewModel()

        stateUseCase.batteryLevelSubject.send(85)

        #expect(sut.batteryLevel == 85)
    }

    @Test
    func lastSyncDateUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _) = makeViewModel()
        let date = Date()

        stateUseCase.lastSyncDateSubject.send(date)

        #expect(sut.lastSyncDate == date)
    }

    @Test
    func syncForwardsToUseCase() {
        let (sut, _, _, fileListUseCase) = makeViewModel()

        sut.sync()

        #expect(fileListUseCase.executeCallCount == 1)
    }

    private func makeViewModel() -> (
        DashboardViewModel, StubDashboardStateUseCase,
        StubDisconnectGarminDeviceUseCase, StubRequestGarminFileListUseCase
    ) {
        let stateUseCase = StubDashboardStateUseCase()
        let disconnectUseCase = StubDisconnectGarminDeviceUseCase()
        let fileListUseCase = StubRequestGarminFileListUseCase()
        let sut = DashboardViewModel(
            stateUseCase: stateUseCase,
            disconnectUseCase: disconnectUseCase,
            requestFileListUseCase: fileListUseCase
        )
        return (sut, stateUseCase, disconnectUseCase, fileListUseCase)
    }
}
