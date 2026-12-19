import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct DashboardViewModelTests {
    @Test
    func disconnectForwardsToUseCase() {
        let (sut, _, _, disconnectUseCase, _) = makeViewModel()

        sut.disconnect()

        #expect(disconnectUseCase.executeCallCount == 1)
    }

    @Test
    func connectionStateUpdatesFromRepository() {
        let (sut, deviceRepository, _, _, _) = makeViewModel()

        deviceRepository.connectionStateSubject.send(.reconnecting)

        #expect(sut.connectionState == .reconnecting)
    }

    @Test
    func connectedDeviceUpdatesFromRepository() {
        let (sut, deviceRepository, _, _, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "vívoactive 5")

        deviceRepository.connectedDeviceSubject.send(device)

        #expect(sut.connectedDevice == device)
    }

    @Test
    func syncStateUpdatesFromRepository() {
        let (sut, _, fileSyncRepository, _, _) = makeViewModel()

        fileSyncRepository.syncStateSubject.send(.fileListReceived(2))

        #expect(sut.syncState == .fileListReceived(2))
    }

    @Test
    func discoveredFilesUpdatesFromRepository() {
        let (sut, _, fileSyncRepository, _, _) = makeViewModel()
        let files = [GarminSyncFile(name: "Monitoring")]

        fileSyncRepository.discoveredFilesSubject.send(files)

        #expect(sut.discoveredFiles == files)
    }

    @Test
    func requestFileListOnConnectWhenSyncEnabled() {
        UserDefaults.standard.set(true, forKey: "syncOnConnect")
        defer { UserDefaults.standard.removeObject(forKey: "syncOnConnect") }
        let (sut, deviceRepository, _, _, fileListUseCase) = makeViewModel()

        deviceRepository.connectionStateSubject.send(.connected)

        #expect(sut.connectionState == .connected)
        #expect(fileListUseCase.executeCallCount == 1)
    }

    @Test
    func requestFileListOnConnectWhenSyncDisabled() {
        UserDefaults.standard.set(false, forKey: "syncOnConnect")
        defer { UserDefaults.standard.removeObject(forKey: "syncOnConnect") }
        let (_, deviceRepository, _, _, fileListUseCase) = makeViewModel()

        deviceRepository.connectionStateSubject.send(.connected)

        #expect(fileListUseCase.executeCallCount == 0)
    }

    @Test
    func noFileListRequestOnOtherConnectionStates() {
        let (_, deviceRepository, _, _, fileListUseCase) = makeViewModel()

        deviceRepository.connectionStateSubject.send(.connecting)
        deviceRepository.connectionStateSubject.send(.reconnecting)
        deviceRepository.connectionStateSubject.send(.disconnected)

        #expect(fileListUseCase.executeCallCount == 0)
    }

    private func makeViewModel() -> (
        DashboardViewModel, StubGarminDeviceRepository, StubGarminFileSyncRepository,
        StubDisconnectGarminDeviceUseCase, StubRequestGarminFileListUseCase
    ) {
        UserDefaults.standard.removeObject(forKey: "syncOnConnect")
        let deviceRepository = StubGarminDeviceRepository()
        let fileSyncRepository = StubGarminFileSyncRepository()
        let disconnectUseCase = StubDisconnectGarminDeviceUseCase()
        let fileListUseCase = StubRequestGarminFileListUseCase()
        let sut = DashboardViewModel(
            deviceRepository: deviceRepository,
            fileSyncRepository: fileSyncRepository,
            disconnectUseCase: disconnectUseCase,
            requestFileListUseCase: fileListUseCase
        )
        return (sut, deviceRepository, fileSyncRepository, disconnectUseCase, fileListUseCase)
    }
}
