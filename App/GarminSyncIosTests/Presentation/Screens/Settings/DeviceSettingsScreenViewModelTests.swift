import Foundation
import Testing
@testable import Domain
@testable import Presentation

@MainActor
struct DeviceSettingsScreenViewModelTests {
    private struct Fixture {
        let sut: DeviceSettingsScreenViewModel
        let disconnectUseCase: DisconnectGarminDeviceUseCaseProtocolMock
        let forgetDeviceUseCase: ForgetDeviceUseCaseProtocolMock
        let connectionState: TestStreamSource<GarminConnectionState>
        let connectedDevice: TestStreamSource<GarminDevice?>
        let batteryLevel: TestStreamSource<Int?>
        let dataDeviceId: TestStreamSource<String?>
        let batteryHistoryUseCase: BatteryHistoryUseCaseProtocolMock
    }

    @Test
    func connectionStateUpdatesFromStateUseCase() async {
        let fixture = await makeViewModel()

        fixture.connectionState.yield(.reconnecting)

        #expect(await waitUntil { fixture.sut.connectionState == .reconnecting })
    }

    @Test
    func connectedDeviceUpdatesFromStateUseCase() async {
        let fixture = await makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")

        fixture.connectedDevice.yield(device)

        #expect(await waitUntil { fixture.sut.connectedDevice == device })
    }

    @Test
    func batteryLevelUpdatesFromStateUseCase() async {
        let fixture = await makeViewModel()

        fixture.batteryLevel.yield(85)

        #expect(await waitUntil { fixture.sut.batteryLevel == 85 })
    }

    @Test
    func batteryHistoryLoadsForTheDataDevice() async {
        let fixture = await makeViewModel()
        let samples = [
            WatchBatterySample(timestamp: Date(), level: 80),
            WatchBatterySample(timestamp: Date().addingTimeInterval(3_600), level: 78),
        ]
        fixture.batteryHistoryUseCase.executeDeviceIdStringSinceDateWatchBatterySampleReturnValue = samples

        fixture.dataDeviceId.yield("device-1")

        #expect(await waitUntil { fixture.sut.batteryHistory == samples })
    }

    @Test
    func batteryHistoryClearsWithoutADataDevice() async {
        let fixture = await makeViewModel()

        fixture.dataDeviceId.yield(nil)

        #expect(await waitUntil { fixture.sut.batteryHistory.isEmpty })
    }

    @Test
    func deviceNameFallsBackToUnknownWhenNoDevice() async {
        let fixture = await makeViewModel()

        #expect(fixture.sut.deviceName == String(localized: "Unknown Device"))
    }

    @Test
    func deviceNameComesFromConnectedDevice() async {
        let fixture = await makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")

        fixture.connectedDevice.yield(device)
        #expect(await waitUntil { fixture.sut.connectedDevice == device })

        #expect(fixture.sut.deviceName == "Test Device")
        #expect(fixture.sut.deviceUUID == device.id.uuidString)
    }

    @Test
    func deviceUUIDIsDashWithoutDevice() async {
        let fixture = await makeViewModel()

        #expect(fixture.sut.deviceUUID == "—")
    }

    @Test
    func connectionStatusMapsConnectionState() async {
        let fixture = await makeViewModel()

        fixture.connectionState.yield(.connected)
        #expect(await waitUntil { fixture.sut.connectionState == .connected })
        #expect(fixture.sut.connectionStatus == String(localized: "Connected"))

        fixture.connectionState.yield(.reconnecting)
        #expect(await waitUntil { fixture.sut.connectionState == .reconnecting })
        #expect(fixture.sut.connectionStatus == String(localized: "Reconnecting…"))

        fixture.connectionState.yield(.connecting)
        #expect(await waitUntil { fixture.sut.connectionState == .connecting })
        #expect(fixture.sut.connectionStatus == String(localized: "Connecting…"))

        fixture.connectionState.yield(.disconnected)
        #expect(await waitUntil { fixture.sut.connectionState == .disconnected })
        #expect(fixture.sut.connectionStatus == String(localized: "Disconnected"))
    }

    @Test
    func batteryTextFormatsLevel() async {
        let fixture = await makeViewModel()

        #expect(fixture.sut.batteryText == "—")

        fixture.batteryLevel.yield(85)
        #expect(await waitUntil { fixture.sut.batteryLevel == 85 })
        #expect(fixture.sut.batteryText == String(format: NSLocalizedString("%d%%", comment: ""), 85))
    }

    @Test
    func disconnectForwardsToUseCase() async {
        let fixture = await makeViewModel()

        fixture.sut.disconnect()

        #expect(await waitUntil { fixture.disconnectUseCase.executeVoidCallsCount == 1 })
    }

    @Test
    func forgetDeviceDisconnectsAndForgets() async {
        let fixture = await makeViewModel()

        fixture.sut.forgetDevice()

        #expect(await waitUntil { fixture.disconnectUseCase.executeVoidCallsCount == 1 })
        #expect(await waitUntil { fixture.forgetDeviceUseCase.executeVoidCallsCount == 1 })
    }

    private func makeViewModel() async -> Fixture {
        let connectionState = TestStreamSource<GarminConnectionState>()
        let connectedDevice = TestStreamSource<GarminDevice?>()
        let batteryLevel = TestStreamSource<Int?>()
        let dataDeviceId = TestStreamSource<String?>()
        let stateUseCase = DashboardStateUseCaseProtocolMock()
        stateUseCase.executeDashboardStateSnapshotReturnValue = DashboardStateSnapshot(
            connectionState: connectionState.stream,
            connectedDevice: connectedDevice.stream,
            bluetoothState: AsyncStream { _ in },
            dataDeviceId: dataDeviceId.stream,
            error: AsyncStream { _ in },
            syncState: AsyncStream { _ in },
            discoveredFiles: AsyncStream { _ in },
            downloadProgress: AsyncStream { _ in },
            batteryLevel: batteryLevel.stream,
            lastSyncDate: AsyncStream { _ in }
        )
        let scanStateUseCase = ScanStateUseCaseProtocolMock()
        scanStateUseCase.executeScanStateSnapshotReturnValue = ScanStateSnapshot(
            bluetoothState: AsyncStream { _ in },
            isScanning: AsyncStream { _ in },
            discoveredDevices: AsyncStream { _ in },
            connectedDevice: connectedDevice.stream,
            connectionState: connectionState.stream,
            error: AsyncStream { _ in },
            hasLastKnownDevice: AsyncStream { _ in },
            pairingState: AsyncStream { _ in }
        )
        let disconnectUseCase = DisconnectGarminDeviceUseCaseProtocolMock()
        let forgetDeviceUseCase = ForgetDeviceUseCaseProtocolMock()
        let batteryHistoryUseCase = BatteryHistoryUseCaseProtocolMock()
        batteryHistoryUseCase.executeDeviceIdStringSinceDateWatchBatterySampleReturnValue = []
        let reconnectLastDeviceUseCase = ReconnectLastDeviceUseCaseProtocolMock()
        let sut = DeviceSettingsScreenViewModel(
            stateUseCase: stateUseCase,
            scanStateUseCase: scanStateUseCase,
            disconnectUseCase: disconnectUseCase,
            forgetDeviceUseCase: forgetDeviceUseCase,
            batteryHistoryUseCase: batteryHistoryUseCase,
            reconnectLastDeviceUseCase: reconnectLastDeviceUseCase
        )
        #expect(await connectionState.waitForSubscription())
        #expect(await connectedDevice.waitForSubscription())
        #expect(await batteryLevel.waitForSubscription())
        #expect(await dataDeviceId.waitForSubscription())
        return Fixture(
            sut: sut,
            disconnectUseCase: disconnectUseCase,
            forgetDeviceUseCase: forgetDeviceUseCase,
            connectionState: connectionState,
            connectedDevice: connectedDevice,
            batteryLevel: batteryLevel,
            dataDeviceId: dataDeviceId,
            batteryHistoryUseCase: batteryHistoryUseCase
        )
    }
}
