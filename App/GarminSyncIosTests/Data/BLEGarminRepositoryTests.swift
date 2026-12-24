import BLEKit
import Foundation
import Testing
@testable import Data
@testable import Domain
@testable import GarminCore

/// Repository state-machine tests: the `.pairing` → `.connected`
/// transition, the stale-communicator and not-pairing guards, the pairing
/// timeout, and the unchanged connecting/disconnected transitions. Drives
/// the repository on its BLE delegate queue exactly like
/// `GarminFileSyncServiceTests` drives the sync service.
struct BLEGarminRepositoryTests {
    private struct Fixture {
        let repository: BLEGarminRepository
        let communicator: CommunicatorV2
        let device: GarminDevice
    }

    private func makeFixture() -> Fixture {
        let transport = CommunicatorTransportMock()
        let repository = BLEGarminRepository()
        // The test simulator's CoreBluetooth XPC connection is invalid and
        // delivers spurious central state callbacks; silence the central's
        // delegate to keep the wired communicator stable (same pattern as
        // GarminFileSyncServiceTests).
        repository.central?.delegate = nil
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        let device = GarminDevice(id: UUID(), name: "Test Watch", rssi: -50)
        return Fixture(repository: repository, communicator: communicator, device: device)
    }

    /// Runs `work` on the repository's BLE delegate queue — the confinement
    /// domain for the state machine.
    private func onBLEQueue<T: Sendable>(_ repository: BLEGarminRepository, _ work: @escaping () -> T) async -> T {
        guard let queue = repository.central?.delegateQueue else { return work() }
        return await withCheckedContinuation { continuation in
            queue.async(execute: DispatchWorkItem {
                continuation.resume(returning: work())
            })
        }
    }

    // MARK: - Packet builders (handle-management exchange)

    private var receiveUUID: UUID { characteristicUUID("6A4E2810-667B-11E3-949A-0800200C9A66") }
    private var transmitUUID: UUID { characteristicUUID("6A4E2820-667B-11E3-949A-0800200C9A66") }

    private func characteristicUUID(_ string: String) -> UUID {
        guard let uuid = UUID(uuidString: string) else {
            Issue.record("Invalid test UUID: \(string)")
            return UUID()
        }
        return uuid
    }

    /// The handle-management exchange the watch answers after
    /// `communicator.start`: the close-all response, then the GFDI register
    /// response, which fires `onGFDIReady`.
    private func completeGFDIHandshake(_ communicator: CommunicatorV2) {
        _ = communicator.start(discovered: DiscoveredMLCharacteristics(
            notifiable: [receiveUUID],
            writable: [transmitUUID]
        ))
        _ = communicator.didReceive(from: receiveUUID, closeAllResponsePacket())
        _ = communicator.didReceive(from: receiveUUID, registerResponsePacket(.gfdi, handle: 5))
    }

    private func closeAllResponsePacket() -> [UInt8] {
        var writer = MessageWriter()
        writer.writeByte(HandleRequestType.closeAllResp.rawValue)
        writer.writeLong(HandleManagementMessage.clientID)
        return [0x00] + writer.bytes
    }

    private func registerResponsePacket(_ service: CommunicatorService, status: UInt8 = 0, handle: UInt8) -> [UInt8] {
        var writer = MessageWriter()
        writer.writeByte(HandleRequestType.registerMLResp.rawValue)
        writer.writeLong(HandleManagementMessage.clientID)
        writer.writeShort(service.rawValue)
        writer.writeByte(status)
        writer.writeByte(handle)
        writer.writeByte(1) // reliable
        return [0x00] + writer.bytes
    }

    /// The GFDI registration rejection the watch answers after
    /// `communicator.start`: a register response with a non-zero status,
    /// which fires the `onGFDIRegistrationFailed` hook.
    private func rejectGFDIRegistration(_ communicator: CommunicatorV2) {
        _ = communicator.start(discovered: DiscoveredMLCharacteristics(
            notifiable: [receiveUUID],
            writable: [transmitUUID]
        ))
        _ = communicator.didReceive(from: receiveUUID, registerResponsePacket(.gfdi, status: 5, handle: 5))
    }

    // MARK: - Tests

    @Test
    func pairingThenConnectedOnlyAfterGFDIReady() async {
        let fixture = makeFixture()
        let repository = fixture.repository
        let states = StreamCollector<GarminConnectionState>()
        _ = startCollecting(repository.connectionState, into: states)
        let passthrough = StreamCollector<Int>()
        repository.onGFDIReady = { passthrough.append(1) }
        #expect(await waitUntil { states.count >= 1 })

        await onBLEQueue(repository) {
            repository.connectionEstablished(device: fixture.device, communicator: fixture.communicator)
        }

        // The BLE link is up but the GFDI handle is not registered yet.
        #expect(await waitUntil { states.values.last == .pairing })
        #expect(!states.values.contains(.connected))
        #expect(passthrough.count == 0)

        // The GFDI register response fires the ready hook: the state flips
        // to `.connected` and the public passthrough fires (R3 wiring).
        await onBLEQueue(repository) { completeGFDIHandshake(fixture.communicator) }

        #expect(await waitUntil { states.values.last == .connected })
        #expect(passthrough.count == 1)
        #expect(await currentValue(of: repository.connectionState) == .connected)
    }

    @Test
    func staleCommunicatorGFDIReadyDoesNotMarkConnected() async {
        let fixture = makeFixture()
        let repository = fixture.repository
        let states = StreamCollector<GarminConnectionState>()
        _ = startCollecting(repository.connectionState, into: states)
        #expect(await waitUntil { states.count >= 1 })

        await onBLEQueue(repository) {
            repository.connectionEstablished(device: fixture.device, communicator: fixture.communicator)
        }
        #expect(await waitUntil { states.values.last == .pairing })

        // A second connection replaces the communicator while pairing.
        let otherTransport = CommunicatorTransportMock()
        let otherCommunicator = CommunicatorV2(transport: otherTransport, onGFDIPacket: { _ in })
        await onBLEQueue(repository) {
            repository.connectionEstablished(device: fixture.device, communicator: otherCommunicator)
        }
        #expect(await waitUntil { states.values.last == .pairing })

        // GFDI ready from the stale communicator must not flip the state.
        await onBLEQueue(repository) { completeGFDIHandshake(fixture.communicator) }
        #expect(await currentValue(of: repository.connectionState) == .pairing)
        try? await Task.sleep(for: .milliseconds(100))
        #expect(!states.values.contains(.connected))

        // GFDI ready from the current communicator completes the connection.
        await onBLEQueue(repository) { completeGFDIHandshake(otherCommunicator) }
        #expect(await waitUntil { states.values.last == .connected })
    }

    @Test
    func gfdiReadyWhileDisconnectedDoesNotMarkConnected() async {
        let fixture = makeFixture()
        let repository = fixture.repository
        let states = StreamCollector<GarminConnectionState>()
        _ = startCollecting(repository.connectionState, into: states)
        #expect(await waitUntil { states.count >= 1 })

        await onBLEQueue(repository) {
            repository.connectionEstablished(device: fixture.device, communicator: fixture.communicator)
        }
        #expect(await waitUntil { states.values.last == .pairing })

        guard let central = repository.central else {
            Issue.record("Expected a BLE central")
            return
        }
        await onBLEQueue(repository) {
            repository.garminCentral(
                central,
                didFailToConnect: DiscoveredGarminDevice(identifier: UUID(), name: "Test Watch", rssi: -50),
                error: nil
            )
        }
        #expect(await waitUntil { states.values.last == .disconnected })

        // GFDI ready from the still-current communicator while not pairing
        // must not emit `.connected`.
        await onBLEQueue(repository) { completeGFDIHandshake(fixture.communicator) }
        #expect(await currentValue(of: repository.connectionState) == .disconnected)
        try? await Task.sleep(for: .milliseconds(100))
        #expect(!states.values.contains(.connected))
    }

    @Test
    func pairingTimeoutPublishesErrorAndDisconnects() async {
        let fixture = makeFixture()
        let repository = fixture.repository
        let states = StreamCollector<GarminConnectionState>()
        _ = startCollecting(repository.connectionState, into: states)
        #expect(await waitUntil { states.count >= 1 })

        await onBLEQueue(repository) {
            repository.connectionEstablished(device: fixture.device, communicator: fixture.communicator)
        }
        #expect(await waitUntil { states.values.last == .pairing })

        await onBLEQueue(repository) { repository.handlePairingTimeout() }

        #expect(await waitUntil { states.values.last == .disconnected })
        #expect(await currentValue(of: repository.connectionState) == .disconnected)
        #expect(await currentValue(of: repository.error) == .some(.pairingTimedOut))
        #expect(await currentValue(of: repository.connectedDevice) == .some(nil))
    }

    @Test
    func pairingTimeoutIsNoOpWhenNotPairing() async {
        let fixture = makeFixture()
        let repository = fixture.repository

        await onBLEQueue(repository) { repository.handlePairingTimeout() }

        #expect(await currentValue(of: repository.connectionState) == .disconnected)
        #expect(await currentValue(of: repository.error) == .some(nil))
    }

    @Test
    func connectReportsConnecting() async {
        let fixture = makeFixture()

        await fixture.repository.connect(to: fixture.device)

        #expect(await currentValue(of: fixture.repository.connectionState) == .connecting)
    }

    @Test
    func cancelWhileConnectingStaysDisconnectedWhenLateConnectArrives() async {
        let fixture = makeFixture()
        let repository = fixture.repository
        let states = StreamCollector<GarminConnectionState>()
        _ = startCollecting(repository.connectionState, into: states)
        let errors = StreamCollector<GarminSyncError?>()
        _ = startCollecting(repository.error, into: errors)
        #expect(await waitUntil { states.count >= 1 })

        // The user taps the device: the repository reports `.connecting`
        // and the connect attempt is in flight.
        await repository.connect(to: fixture.device)
        #expect(await currentValue(of: repository.connectionState) == .connecting)

        // The user taps Cancel while `.connecting`: no connected device
        // exists yet, so the repository cancels the pending attempt at the
        // central and reports `.disconnected`.
        await repository.disconnect()
        #expect(await currentValue(of: repository.connectionState) == .disconnected)

        guard let central = repository.central else {
            Issue.record("Expected a BLE central")
            return
        }

        // CoreBluetooth answers the cancelled attempt with a failure
        // callback; it must not surface as a connection-failed error.
        await onBLEQueue(repository) {
            repository.garminCentral(
                central,
                didFailToConnect: DiscoveredGarminDevice(
                    identifier: fixture.device.id,
                    name: fixture.device.name,
                    rssi: fixture.device.rssi
                ),
                error: nil
            )
        }
        #expect(await currentValue(of: repository.connectionState) == .disconnected)
        try? await Task.sleep(for: .milliseconds(100))
        #expect(!errors.values.contains { $0 == .some(.connectionFailed(deviceName: "Test Watch")) })

        // A late didConnect for the cancelled attempt (the connection
        // completed before the cancel took effect) must drop the link
        // immediately instead of re-entering `.pairing`.
        await onBLEQueue(repository) {
            repository.connectionEstablished(device: fixture.device, communicator: fixture.communicator)
        }
        #expect(await currentValue(of: repository.connectionState) == .disconnected)
        try? await Task.sleep(for: .milliseconds(100))
        #expect(!states.values.contains(.pairing))
        #expect(await currentValue(of: repository.connectionState) == .disconnected)

        // Re-tapping the same device starts a fresh attempt: the
        // cancellation must not block it.
        await repository.connect(to: fixture.device)
        #expect(await currentValue(of: repository.connectionState) == .connecting)
        await onBLEQueue(repository) {
            repository.connectionEstablished(device: fixture.device, communicator: fixture.communicator)
        }
        #expect(await waitUntil { states.values.last == .pairing })
    }

    @Test
    func bluetoothOffReportsDisconnected() async {
        let fixture = makeFixture()
        let repository = fixture.repository
        let states = StreamCollector<GarminConnectionState>()
        _ = startCollecting(repository.connectionState, into: states)
        #expect(await waitUntil { states.count >= 1 })

        await onBLEQueue(repository) {
            repository.connectionEstablished(device: fixture.device, communicator: fixture.communicator)
        }
        #expect(await waitUntil { states.values.last == .pairing })

        guard let central = repository.central else {
            Issue.record("Expected a BLE central")
            return
        }
        await onBLEQueue(repository) {
            repository.garminCentral(central, didUpdateState: .poweredOff)
        }

        #expect(await waitUntil { states.values.last == .disconnected })
        #expect(await currentValue(of: repository.connectionState) == .disconnected)
    }

    // MARK: - Fresh-install power-on handling

    /// Builds a repository with the central's delegate silenced (same
    /// simulator pattern as `makeFixture`) and a configurable auto-connect
    /// predicate.
    private func makePowerOnRepository(shouldAutoConnect: @escaping @Sendable () -> Bool) -> BLEGarminRepository {
        let repository = BLEGarminRepository(shouldAutoConnect: shouldAutoConnect)
        repository.central?.delegate = nil
        return repository
    }

    @Test
    func powerOnWithAutoConnectDisabledSurfacesConnectedDevicesWithoutConnecting() async {
        let repository = makePowerOnRepository(shouldAutoConnect: { false })
        let device = DiscoveredGarminDevice(identifier: UUID(), name: "Test Watch", rssi: 0)

        await onBLEQueue(repository) {
            repository.handleBluetoothPoweredOn(connectedDevices: [device])
        }

        // No automatic connect: the state machine stays disconnected and
        // no device becomes the connected device.
        #expect(await currentValue(of: repository.connectionState) == .disconnected)
        #expect(await currentValue(of: repository.connectedDevice) == .some(nil))
        // The OS-connected watch is surfaced in the discovered list so the
        // user can explicitly tap it.
        #expect(await currentValue(of: repository.discoveredDevices)?.map(\.id) == [device.identifier])
    }

    @Test
    func connectedDevicesRemainListedWhenScanningStarts() async {
        let repository = makePowerOnRepository(shouldAutoConnect: { false })
        guard let central = repository.central else {
            Issue.record("Expected a BLE central")
            return
        }
        let device = DiscoveredGarminDevice(identifier: UUID(), name: "Test Watch", rssi: 0)

        // Bluetooth reports powered on (the simulator central yields no
        // connected devices of its own).
        await onBLEQueue(repository) {
            repository.garminCentral(central, didUpdateState: .poweredOn)
        }
        // The OS-connected watch is surfaced for the setup list.
        await onBLEQueue(repository) {
            repository.handleBluetoothPoweredOn(connectedDevices: [device])
        }
        #expect(await currentValue(of: repository.discoveredDevices)?.map(\.id) == [device.identifier])

        // Starting a scan clears the discovered list; the connected device
        // must be re-merged and remain listed.
        await onBLEQueue(repository) {
            repository.startScanningOnQueue(connectedDevices: [device])
        }
        #expect(await currentValue(of: repository.discoveredDevices)?.map(\.id) == [device.identifier])
        #expect(await currentValue(of: repository.isScanning) == .some(true))
    }

    @Test
    func connectedDevicesAreDedupedByIdentifier() async {
        let repository = makePowerOnRepository(shouldAutoConnect: { false })
        guard let central = repository.central else {
            Issue.record("Expected a BLE central")
            return
        }
        let identifier = UUID()
        let device = DiscoveredGarminDevice(identifier: identifier, name: "Test Watch", rssi: -50)

        await onBLEQueue(repository) {
            repository.garminCentral(central, didUpdateState: .poweredOn)
        }
        // The watch was already discovered by a scan advertisement...
        await onBLEQueue(repository) {
            repository.garminCentral(central, didDiscover: device)
        }
        // ...and is also OS-connected: power-on surfacing must not list it
        // twice.
        await onBLEQueue(repository) {
            repository.handleBluetoothPoweredOn(connectedDevices: [device])
        }
        #expect(await currentValue(of: repository.discoveredDevices)?.count == 1)

        // The scan-start re-merge keeps a single entry as well.
        await onBLEQueue(repository) {
            repository.startScanningOnQueue(connectedDevices: [device])
        }
        #expect(await currentValue(of: repository.discoveredDevices)?.count == 1)
        #expect(await currentValue(of: repository.discoveredDevices)?.first?.id == identifier)
    }

    @Test
    func powerOnWithAutoConnectEnabledAdoptsConnectedDevice() async {
        let repository = makePowerOnRepository(shouldAutoConnect: { true })
        let device = DiscoveredGarminDevice(identifier: UUID(), name: "Test Watch", rssi: 0)

        await onBLEQueue(repository) {
            repository.handleBluetoothPoweredOn(connectedDevices: [device])
        }

        // The existing adopt behavior is unchanged: the OS-connected watch
        // becomes the connecting device.
        #expect(await currentValue(of: repository.connectionState) == .connecting)
        #expect(
            repository.currentConnectedDevice
                == GarminDevice(id: device.identifier, name: device.name, rssi: device.rssi)
        )
    }

    // MARK: - Stepped pairing flow

    /// Drives Bluetooth power-on through the delegate callback (the central's
    /// delegate is silenced in the fixture, so the state must be driven
    /// explicitly).
    private func powerOn(_ repository: BLEGarminRepository) async {
        guard let central = repository.central else {
            Issue.record("Expected a BLE central")
            return
        }
        await onBLEQueue(repository) {
            repository.garminCentral(central, didUpdateState: .poweredOn)
        }
    }

    /// Drives the explicit device-list flow up to the GFDI-ready wait:
    /// tap → askBond → Pair → connecting → didConnect → initializing.
    private func startExplicitPairing(fixture: Fixture) async {
        let repository = fixture.repository
        await powerOn(repository)
        await repository.startPairing(to: fixture.device)
        await repository.confirmPairing()
        await onBLEQueue(repository) {
            repository.connectionEstablished(device: fixture.device, communicator: fixture.communicator)
        }
    }

    @Test
    func startPairingRequiresBluetoothOn() async {
        let fixture = makeFixture()
        // The fixture's central delegate is silenced, so the Bluetooth state
        // stays `.unknown` and the flow must not start.
        await fixture.repository.startPairing(to: fixture.device)

        #expect(await currentValue(of: fixture.repository.pairingState)?.phase == .idle)
        #expect(await currentValue(of: fixture.repository.connectionState) == .disconnected)
    }

    @Test
    func startPairingEntersAskBondWithoutConnecting() async {
        let fixture = makeFixture()
        let repository = fixture.repository
        await powerOn(repository)

        await repository.startPairing(to: fixture.device)

        let state = await currentValue(of: repository.pairingState)
        #expect(state?.phase == .askBond)
        #expect(state?.steps[.bond] == .active)
        #expect(state?.steps[.connect] == .pending)
        #expect(state?.steps[.initialize] == .pending)
        // No connection requested yet: the coarse state is untouched.
        #expect(await currentValue(of: repository.connectionState) == .disconnected)
    }

    @Test
    func startPairingIsIgnoredWhileFlowIsActive() async {
        let fixture = makeFixture()
        let repository = fixture.repository
        await powerOn(repository)
        await repository.startPairing(to: fixture.device)
        #expect(await currentValue(of: repository.pairingState)?.phase == .askBond)

        // A second tap while the flow is active must not restart it.
        await repository.startPairing(to: GarminDevice(id: UUID(), name: "Other Watch", rssi: -60))

        let state = await currentValue(of: repository.pairingState)
        #expect(state?.phase == .askBond)
        #expect(state?.steps[.bond] == .active)
    }

    @Test
    func confirmPairingProceedsToConnectingWithBondActive() async {
        let fixture = makeFixture()
        let repository = fixture.repository
        await powerOn(repository)
        await repository.startPairing(to: fixture.device)

        await repository.confirmPairing()

        let state = await currentValue(of: repository.pairingState)
        // The Bond step stays active on the explicit flow — it is never
        // skipped; there is no skip path.
        #expect(state?.phase == .connecting)
        #expect(state?.steps[.bond] == .active)
        #expect(state?.steps[.connect] == .active)
        #expect(state?.steps[.initialize] == .pending)
        #expect(await currentValue(of: repository.connectionState) == .connecting)
    }

    @Test
    func explicitFlowReachesInitializedAtGFDIReady() async {
        let fixture = makeFixture()
        let repository = fixture.repository
        let states = StreamCollector<GarminConnectionState>()
        _ = startCollecting(repository.connectionState, into: states)
        let passthrough = StreamCollector<Int>()
        repository.onGFDIReady = { passthrough.append(1) }
        #expect(await waitUntil { states.count >= 1 })

        await startExplicitPairing(fixture: fixture)

        // didConnect: Connect done, Initialize active, Bond still active.
        let initializing = await currentValue(of: repository.pairingState)
        #expect(initializing?.phase == .initializing)
        #expect(initializing?.steps[.bond] == .active)
        #expect(initializing?.steps[.connect] == .done)
        #expect(initializing?.steps[.initialize] == .active)
        #expect(await currentValue(of: repository.connectionState) == .pairing)

        // The GFDI handshake completes the flow: Initialize and Bond done.
        await onBLEQueue(repository) { completeGFDIHandshake(fixture.communicator) }

        #expect(await waitUntil { states.values.last == .connected })
        let initialized = await currentValue(of: repository.pairingState)
        #expect(initialized?.phase == .initialized)
        #expect(initialized?.steps[.bond] == .done)
        #expect(initialized?.steps[.connect] == .done)
        #expect(initialized?.steps[.initialize] == .done)
        #expect(passthrough.count == 1)
    }

    @Test
    func gfdiRegistrationRejectionFailsPairingFlow() async {
        let fixture = makeFixture()
        let repository = fixture.repository
        await startExplicitPairing(fixture: fixture)
        #expect(await currentValue(of: repository.pairingState)?.phase == .initializing)

        // The watch rejects the GFDI service registration.
        await onBLEQueue(repository) { rejectGFDIRegistration(fixture.communicator) }

        #expect(await currentValue(of: repository.error) == .some(.pairingRegistrationRejected))
        let state = await currentValue(of: repository.pairingState)
        #expect(state?.phase == .failed(message: nil))
        #expect(state?.steps[.bond] == .failed)
        #expect(state?.steps[.initialize] == .failed)
        #expect(await currentValue(of: repository.connectionState) == .disconnected)
    }

    @Test
    func pairingWriteFailureBeforeGFDIReadyPublishesConfirmationError() async {
        let fixture = makeFixture()
        let repository = fixture.repository
        await startExplicitPairing(fixture: fixture)
        #expect(await currentValue(of: repository.pairingState)?.phase == .initializing)

        // The initial setup write fails before the GFDI handle was
        // registered — simulating the user declining the iOS system pair
        // prompt. There is no fallback to an unpaired connection.
        await onBLEQueue(repository) {
            repository.pairingErrorReported(connectionIdentifier: fixture.device.id)
        }

        #expect(await currentValue(of: repository.error) == .some(.pairingConfirmationFailed))
        let state = await currentValue(of: repository.pairingState)
        #expect(state?.phase == .failed(message: nil))
        #expect(state?.steps[.bond] == .failed)
        #expect(state?.steps[.initialize] == .failed)
        #expect(await currentValue(of: repository.connectionState) == .disconnected)

        // Retry: re-selecting the watch re-enters askBond cleanly.
        await repository.startPairing(to: fixture.device)
        let retry = await currentValue(of: repository.pairingState)
        #expect(retry?.phase == .askBond)
        #expect(retry?.steps[.bond] == .active)
    }

    @Test
    func pairingTimeoutFailsActiveSteps() async {
        let fixture = makeFixture()
        let repository = fixture.repository
        await startExplicitPairing(fixture: fixture)
        #expect(await currentValue(of: repository.pairingState)?.phase == .initializing)

        await onBLEQueue(repository) { repository.handlePairingTimeout() }

        #expect(await currentValue(of: repository.error) == .some(.pairingTimedOut))
        let state = await currentValue(of: repository.pairingState)
        #expect(state?.phase == .failed(message: nil))
        #expect(state?.steps[.bond] == .failed)
        #expect(state?.steps[.initialize] == .failed)
        #expect(await currentValue(of: repository.connectionState) == .disconnected)
    }

    @Test
    func didFailToConnectWhileConnectingFailsConnectStep() async {
        let fixture = makeFixture()
        let repository = fixture.repository
        await powerOn(repository)
        await repository.startPairing(to: fixture.device)
        await repository.confirmPairing()
        #expect(await currentValue(of: repository.pairingState)?.phase == .connecting)

        guard let central = repository.central else {
            Issue.record("Expected a BLE central")
            return
        }
        await onBLEQueue(repository) {
            repository.garminCentral(
                central,
                didFailToConnect: DiscoveredGarminDevice(
                    identifier: fixture.device.id,
                    name: fixture.device.name,
                    rssi: fixture.device.rssi
                ),
                error: nil
            )
        }

        #expect(await currentValue(of: repository.error) == .some(.connectionFailed(deviceName: "Test Watch")))
        let state = await currentValue(of: repository.pairingState)
        #expect(state?.phase == .failed(message: nil))
        #expect(state?.steps[.connect] == .failed)
        #expect(await currentValue(of: repository.connectionState) == .disconnected)
    }

    @Test
    func disconnectDuringInitializingResetsPairingState() async {
        let fixture = makeFixture()
        let repository = fixture.repository
        await startExplicitPairing(fixture: fixture)
        #expect(await currentValue(of: repository.pairingState)?.phase == .initializing)

        // User cancel: the pairing flow resets immediately...
        await repository.disconnect()
        #expect(await currentValue(of: repository.pairingState)?.phase == .idle)

        // ...and the central's disconnect confirmation completes the
        // transition to .disconnected.
        await onBLEQueue(repository) { repository.handleDidDisconnectOnQueue() }
        #expect(await currentValue(of: repository.pairingState)?.phase == .idle)
        #expect(await currentValue(of: repository.connectionState) == .disconnected)
    }

    @Test
    func disconnectDuringAskBondResetsWithoutError() async {
        let fixture = makeFixture()
        let repository = fixture.repository
        await powerOn(repository)
        await repository.startPairing(to: fixture.device)
        #expect(await currentValue(of: repository.pairingState)?.phase == .askBond)

        // Leaving during askBond (no connection requested) resets the
        // pairing state without an error.
        await repository.disconnect()

        #expect(await currentValue(of: repository.pairingState)?.phase == .idle)
        #expect(await currentValue(of: repository.connectionState) == .disconnected)
        #expect(await currentValue(of: repository.error) == .some(nil))
    }

    @Test
    func directConnectSeedsSkippedBondStep() async {
        let fixture = makeFixture()
        let repository = fixture.repository

        // The background-sync/reconnect path connects directly: bond
        // skipped, no UI, straight to connecting.
        await repository.connect(to: fixture.device)

        let state = await currentValue(of: repository.pairingState)
        #expect(state?.phase == .connecting)
        #expect(state?.steps[.bond] == .skipped)
        #expect(state?.steps[.connect] == .active)
        #expect(state?.steps[.initialize] == .pending)
        #expect(await currentValue(of: repository.connectionState) == .connecting)
    }
}
