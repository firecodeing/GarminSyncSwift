import Foundation
import Testing
@testable import Domain
@testable import Presentation

@MainActor
struct ScanScreenViewModelTests {
    private struct Fixture {
        let sut: ScanScreenViewModel
        let startScanningUseCase: StartScanningUseCaseProtocolMock
        let stopScanningUseCase: StopScanningUseCaseProtocolMock
        let startPairingUseCase: StartGarminPairingUseCaseProtocolMock
        let confirmPairingUseCase: ConfirmGarminPairingUseCaseProtocolMock
        let disconnectUseCase: DisconnectGarminDeviceUseCaseProtocolMock
        let reconnectUseCase: ReconnectLastDeviceUseCaseProtocolMock
        let bluetoothState: TestStreamSource<BluetoothState>
        let isScanning: TestStreamSource<Bool>
        let discoveredDevices: TestStreamSource<[GarminDevice]>
        let connectedDevice: TestStreamSource<GarminDevice?>
        let connectionState: TestStreamSource<GarminConnectionState>
        let error: TestStreamSource<GarminSyncError?>
        let hasLastKnownDevice: TestStreamSource<Bool>
        let pairingState: TestStreamSource<GarminPairingState>
    }

    @Test
    func startScanningForwardsToUseCase() async {
        let fixture = await makeViewModel()

        fixture.sut.startScanning()

        #expect(await waitUntil { fixture.startScanningUseCase.executeVoidCallsCount == 1 })
    }

    @Test
    func stopScanningForwardsToUseCase() async {
        let fixture = await makeViewModel()

        fixture.sut.stopScanning()

        #expect(await waitUntil { fixture.stopScanningUseCase.executeVoidCallsCount == 1 })
    }

    @Test
    func connectForwardsToStartPairingUseCase() async {
        let fixture = await makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device", rssi: -50)
        fixture.sut.discoveredDevices = [device]

        let row = ScannedDeviceRow(
            name: "Test Device",
            idText: device.id.uuidString,
            signalText: "-50 dBm",
            rssi: -50
        )
        fixture.sut.connect(toRow: row)

        #expect(await waitUntil { fixture.startPairingUseCase.executeToDeviceGarminDeviceVoidCallsCount == 1 })
        #expect(fixture.startPairingUseCase.executeToDeviceGarminDeviceVoidReceivedDevice == device)
    }

    @Test
    func confirmPairingForwardsToUseCase() async {
        let fixture = await makeViewModel()

        fixture.sut.confirmPairing()

        #expect(await waitUntil { fixture.confirmPairingUseCase.executeVoidCallsCount == 1 })
    }

    @Test
    func reconnectToLastDeviceForwardsToUseCase() async {
        let fixture = await makeViewModel()

        fixture.sut.reconnectToLastDevice()

        #expect(await waitUntil { fixture.reconnectUseCase.executeVoidCallsCount == 1 })
    }

    @Test
    func signalBadgeDerivesLocalizedTextAndZoneTint() async {
        let fixture = await makeViewModel()
        let strong = GarminDevice(id: UUID(), name: nil, rssi: -50)
        let weak = GarminDevice(id: UUID(), name: "Weak Watch", rssi: -90)

        let strongBadge = fixture.sut.signalBadge(for: strong)
        #expect(strongBadge.text == "-50 dBm")
        #expect(strongBadge.tint == .good)
        #expect(fixture.sut.signalBadge(for: weak).tint == .warn)

        // The name fallback and the found-count text are display
        // derivations of the view model, not of the view.
        #expect(fixture.sut.displayName(for: strong) == "Unknown Device")
        #expect(fixture.sut.displayName(for: weak) == "Weak Watch")

        fixture.sut.discoveredDevices = [strong, weak]
        #expect(fixture.sut.discoveredCountText == "2 devices found")
    }

    @Test
    func cancelPairingForwardsToDisconnectUseCase() async {
        let fixture = await makeViewModel()

        fixture.sut.cancelPairing()

        #expect(await waitUntil { fixture.disconnectUseCase.executeVoidCallsCount == 1 })
    }

    @Test
    func bluetoothStateUpdatesFromStateUseCase() async {
        let fixture = await makeViewModel()

        fixture.bluetoothState.yield(.poweredOn)

        #expect(await waitUntil { fixture.sut.bluetoothState == .poweredOn })
    }

    @Test
    func isScanningUpdatesFromStateUseCase() async {
        let fixture = await makeViewModel()

        fixture.isScanning.yield(true)

        #expect(await waitUntil { fixture.sut.isScanning })
    }

    @Test
    func discoveredDevicesUpdatesFromStateUseCase() async {
        let fixture = await makeViewModel()
        let devices = [GarminDevice(id: UUID(), name: "Test Device", rssi: -50)]

        fixture.discoveredDevices.yield(devices)

        #expect(await waitUntil { fixture.sut.discoveredDevices == devices })
    }

    @Test
    func hasLastKnownDeviceUpdatesFromStateUseCase() async {
        let fixture = await makeViewModel()

        fixture.hasLastKnownDevice.yield(true)

        #expect(await waitUntil { fixture.sut.hasLastKnownDevice })
    }

    @Test
    func connectedDeviceUpdatesFromStateUseCase() async {
        let fixture = await makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device", rssi: -50)

        fixture.connectedDevice.yield(device)
        #expect(await waitUntil { fixture.sut.connectedDevice == device })

        fixture.connectedDevice.yield(nil)
        #expect(await waitUntil { fixture.sut.connectedDevice == nil })
    }

    @Test
    func connectionStateUpdatesFromStateUseCase() async {
        let fixture = await makeViewModel()

        fixture.connectionState.yield(.pairing)
        #expect(await waitUntil { fixture.sut.connectionState == .pairing })

        fixture.connectionState.yield(.connected)
        #expect(await waitUntil { fixture.sut.connectionState == .connected })
    }

    @Test
    func errorMessageUpdatesFromStateUseCaseAndDismissClears() async {
        let fixture = await makeViewModel()

        fixture.error.yield(.connectionFailed(deviceName: "Test Device"))
        #expect(await waitUntil { fixture.sut.errorMessage == "Failed to connect to Test Device" })

        fixture.sut.dismissError()
        #expect(fixture.sut.errorMessage == nil)
    }

    @Test
    func bluetoothPowerOnAutoStartsScanningWhenScreenIsActive() async {
        let fixture = await makeViewModel()

        fixture.sut.appear()
        fixture.bluetoothState.yield(.poweredOn)

        #expect(await waitUntil { fixture.startScanningUseCase.executeVoidCallsCount == 1 })
    }

    @Test
    func bluetoothPowerOnDoesNotStartScanningWhenScreenIsInactive() async {
        let fixture = await makeViewModel()

        fixture.bluetoothState.yield(.poweredOn)
        #expect(await waitUntil { fixture.sut.bluetoothState == .poweredOn })

        #expect(fixture.startScanningUseCase.executeVoidCallsCount == 0)
    }

    @Test
    func connectionDropRestartsScanningWhenScreenIsActive() async {
        let fixture = await makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device", rssi: -50)

        fixture.sut.appear()
        fixture.connectedDevice.yield(device)
        #expect(await waitUntil { fixture.sut.connectedDevice == device })
        fixture.connectedDevice.yield(nil)

        #expect(await waitUntil { fixture.startScanningUseCase.executeVoidCallsCount == 1 })
    }

    @Test
    func disappearStopsScanning() async {
        let fixture = await makeViewModel()

        fixture.sut.appear()
        fixture.isScanning.yield(true)
        #expect(await waitUntil { fixture.sut.isScanning })
        fixture.sut.disappear()

        #expect(await waitUntil { fixture.stopScanningUseCase.executeVoidCallsCount == 1 })
    }

    @Test
    func disappearReconnectsToLastDeviceWhenScanWasRunningWithoutConnection() async {
        let fixture = await makeViewModel()

        fixture.sut.appear()
        fixture.isScanning.yield(true)
        #expect(await waitUntil { fixture.sut.isScanning })
        fixture.hasLastKnownDevice.yield(true)
        #expect(await waitUntil { fixture.sut.hasLastKnownDevice })
        fixture.sut.disappear()

        #expect(await waitUntil { fixture.reconnectUseCase.executeVoidCallsCount == 1 })
    }

    @Test
    func disappearDoesNotReconnectWhenDeviceIsConnected() async {
        let fixture = await makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device", rssi: -50)

        fixture.sut.appear()
        fixture.isScanning.yield(true)
        #expect(await waitUntil { fixture.sut.isScanning })
        fixture.hasLastKnownDevice.yield(true)
        #expect(await waitUntil { fixture.sut.hasLastKnownDevice })
        fixture.connectedDevice.yield(device)
        #expect(await waitUntil { fixture.sut.connectedDevice == device })
        fixture.sut.disappear()

        #expect(await waitUntil { fixture.stopScanningUseCase.executeVoidCallsCount == 1 })
        #expect(fixture.reconnectUseCase.executeVoidCallsCount == 0)
    }

    @Test
    func scanStateIsBluetoothOffWhenBluetoothIsNotPoweredOn() async {
        let fixture = await makeViewModel()
        // Pin the device behavior: the simulator default bypasses the
        // Bluetooth gate so the scan UI stays explorable without hardware.
        fixture.sut.isBluetoothGateActive = true

        fixture.bluetoothState.yield(.poweredOff)

        #expect(await waitUntil { fixture.sut.scanState == .bluetoothOff })
    }

    @Test
    func scanStateIsBluetoothOffWhileBluetoothStateIsUnknown() async {
        let fixture = await makeViewModel()
        fixture.sut.isBluetoothGateActive = true

        #expect(fixture.sut.scanState == .bluetoothOff)
    }

    @Test
    func scanStateIsWelcomeWhenIdleWithNoDevices() async {
        let fixture = await makeViewModel()

        fixture.bluetoothState.yield(.poweredOn)

        #expect(await waitUntil { fixture.sut.scanState == .welcome })
    }

    @Test
    func scanStateIsScanningWhenScanRunsWithoutDevices() async {
        let fixture = await makeViewModel()

        fixture.bluetoothState.yield(.poweredOn)
        fixture.isScanning.yield(true)

        #expect(await waitUntil { fixture.sut.scanState == .scanning })
    }

    @Test
    func scanStateIsDeviceListWhenDevicesAreDiscovered() async {
        let fixture = await makeViewModel()
        let devices = [GarminDevice(id: UUID(), name: "Test Device", rssi: -50)]

        fixture.bluetoothState.yield(.poweredOn)
        fixture.isScanning.yield(true)
        fixture.discoveredDevices.yield(devices)

        #expect(await waitUntil { fixture.sut.scanState == .deviceList })
    }

    @Test
    func scanStateDeviceListWinsOverScanning() async {
        let fixture = await makeViewModel()

        fixture.bluetoothState.yield(.poweredOn)
        fixture.isScanning.yield(true)
        #expect(await waitUntil { fixture.sut.scanState == .scanning })
        fixture.discoveredDevices.yield([GarminDevice(id: UUID(), name: "Test Device", rssi: -50)])

        #expect(await waitUntil { fixture.sut.scanState == .deviceList })
    }

    @Test
    func scanStateBluetoothOffWinsOverDeviceList() async {
        let fixture = await makeViewModel()
        fixture.sut.isBluetoothGateActive = true

        fixture.bluetoothState.yield(.poweredOn)
        fixture.discoveredDevices.yield([GarminDevice(id: UUID(), name: "Test Device", rssi: -50)])
        #expect(await waitUntil { fixture.sut.scanState == .deviceList })
        fixture.bluetoothState.yield(.poweredOff)

        #expect(await waitUntil { fixture.sut.scanState == .bluetoothOff })
    }

    @Test
    func scanStateIsPairingWhileConnectionStateIsPairing() async {
        let fixture = await makeViewModel()
        let devices = [GarminDevice(id: UUID(), name: "Test Device", rssi: -50)]

        fixture.bluetoothState.yield(.poweredOn)
        fixture.discoveredDevices.yield(devices)
        #expect(await waitUntil { fixture.sut.scanState == .deviceList })
        fixture.connectionState.yield(.pairing)

        #expect(await waitUntil { fixture.sut.scanState == .pairing })
    }

    @Test
    func scanStateIsPairingWhileConnecting() async {
        let fixture = await makeViewModel()

        fixture.bluetoothState.yield(.poweredOn)
        fixture.connectionState.yield(.connecting)

        #expect(await waitUntil { fixture.sut.scanState == .pairing })
    }

    @Test
    func scanStateRestoresDeviceListAfterPairingCompletes() async {
        let fixture = await makeViewModel()
        let devices = [GarminDevice(id: UUID(), name: "Test Device", rssi: -50)]

        fixture.bluetoothState.yield(.poweredOn)
        fixture.discoveredDevices.yield(devices)
        fixture.connectionState.yield(.pairing)
        #expect(await waitUntil { fixture.sut.scanState == .pairing })
        fixture.connectionState.yield(.connected)
        // A connected link shows the connected confirmation; the screen
        // auto-dismisses via isConnectionReady.
        #expect(await waitUntil { fixture.sut.scanState == .pairing })
        fixture.connectionState.yield(.disconnected)
        // With the link down the discovery state returns.
        #expect(await waitUntil { fixture.sut.scanState == .deviceList })
    }

    @Test
    func scanStateBluetoothOffWinsOverPairing() async {
        let fixture = await makeViewModel()
        fixture.sut.isBluetoothGateActive = true

        fixture.bluetoothState.yield(.poweredOn)
        fixture.connectionState.yield(.pairing)
        #expect(await waitUntil { fixture.sut.scanState == .pairing })
        fixture.bluetoothState.yield(.poweredOff)

        #expect(await waitUntil { fixture.sut.scanState == .bluetoothOff })
    }

    @Test
    func scanStateIsPairingDuringActivePairingPhasesEvenWithDevices() async {
        let fixture = await makeViewModel()
        let devices = [GarminDevice(id: UUID(), name: "Test Device", rssi: -50)]

        fixture.bluetoothState.yield(.poweredOn)
        fixture.discoveredDevices.yield(devices)
        #expect(await waitUntil { fixture.sut.scanState == .deviceList })

        // The device list must not show during an active pairing flow.
        for phase: GarminPairingPhase in [.askBond, .connecting, .initializing] {
            fixture.pairingState.yield(GarminPairingState().withPhase(phase))
            #expect(await waitUntil { fixture.sut.scanState == .pairing })
        }
    }

    @Test
    func scanStateRestoresDeviceListAfterPairingFailure() async {
        let fixture = await makeViewModel()
        let devices = [GarminDevice(id: UUID(), name: "Test Device", rssi: -50)]

        fixture.bluetoothState.yield(.poweredOn)
        fixture.discoveredDevices.yield(devices)
        fixture.pairingState.yield(GarminPairingState().withPhase(.initializing))
        #expect(await waitUntil { fixture.sut.scanState == .pairing })

        // A retained failed phase does not show the pairing UI.
        fixture.pairingState.yield(GarminPairingState().withPhase(.failed(message: nil)))

        #expect(await waitUntil { fixture.sut.scanState == .deviceList })
    }

    @Test
    func disappearDuringActivePairingPhaseForwardsDisconnect() async {
        let fixture = await makeViewModel()

        fixture.sut.appear()
        fixture.pairingState.yield(GarminPairingState().withPhase(.connecting))
        #expect(await waitUntil { fixture.sut.pairingState.phase == .connecting })
        fixture.sut.disappear()

        #expect(await waitUntil { fixture.disconnectUseCase.executeVoidCallsCount == 1 })
    }

    @Test
    func disappearAfterInitializedDoesNotDisconnect() async {
        let fixture = await makeViewModel()

        fixture.sut.appear()
        fixture.pairingState.yield(GarminPairingState().withPhase(.initialized))
        #expect(await waitUntil { fixture.sut.pairingState.phase == .initialized })
        fixture.sut.disappear()

        try? await Task.sleep(for: .milliseconds(100))
        #expect(fixture.disconnectUseCase.executeVoidCallsCount == 0)
    }

    private func makeViewModel() async -> Fixture {
        let bluetoothState = TestStreamSource<BluetoothState>()
        let isScanning = TestStreamSource<Bool>()
        let discoveredDevices = TestStreamSource<[GarminDevice]>()
        let connectedDevice = TestStreamSource<GarminDevice?>()
        let connectionState = TestStreamSource<GarminConnectionState>()
        let error = TestStreamSource<GarminSyncError?>()
        let hasLastKnownDevice = TestStreamSource<Bool>()
        let pairingState = TestStreamSource<GarminPairingState>()
        let stateUseCase = ScanStateUseCaseProtocolMock()
        stateUseCase.executeScanStateSnapshotReturnValue = ScanStateSnapshot(
            bluetoothState: bluetoothState.stream,
            isScanning: isScanning.stream,
            discoveredDevices: discoveredDevices.stream,
            connectedDevice: connectedDevice.stream,
            connectionState: connectionState.stream,
            error: error.stream,
            hasLastKnownDevice: hasLastKnownDevice.stream,
            pairingState: pairingState.stream
        )
        let startScanningUseCase = StartScanningUseCaseProtocolMock()
        let stopScanningUseCase = StopScanningUseCaseProtocolMock()
        let startPairingUseCase = StartGarminPairingUseCaseProtocolMock()
        let confirmPairingUseCase = ConfirmGarminPairingUseCaseProtocolMock()
        let disconnectUseCase = DisconnectGarminDeviceUseCaseProtocolMock()
        let reconnectUseCase = ReconnectLastDeviceUseCaseProtocolMock()
        let sut = ScanScreenViewModel(
            stateUseCase: stateUseCase,
            startScanningUseCase: startScanningUseCase,
            stopScanningUseCase: stopScanningUseCase,
            startPairingUseCase: startPairingUseCase,
            confirmPairingUseCase: confirmPairingUseCase,
            disconnectUseCase: disconnectUseCase,
            reconnectLastDeviceUseCase: reconnectUseCase
        )
        #expect(await bluetoothState.waitForSubscription())
        #expect(await isScanning.waitForSubscription())
        #expect(await discoveredDevices.waitForSubscription())
        #expect(await connectedDevice.waitForSubscription())
        #expect(await connectionState.waitForSubscription())
        #expect(await error.waitForSubscription())
        #expect(await hasLastKnownDevice.waitForSubscription())
        #expect(await pairingState.waitForSubscription())
        return Fixture(
            sut: sut,
            startScanningUseCase: startScanningUseCase,
            stopScanningUseCase: stopScanningUseCase,
            startPairingUseCase: startPairingUseCase,
            confirmPairingUseCase: confirmPairingUseCase,
            disconnectUseCase: disconnectUseCase,
            reconnectUseCase: reconnectUseCase,
            bluetoothState: bluetoothState,
            isScanning: isScanning,
            discoveredDevices: discoveredDevices,
            connectedDevice: connectedDevice,
            connectionState: connectionState,
            error: error,
            hasLastKnownDevice: hasLastKnownDevice,
            pairingState: pairingState
        )
    }
}
