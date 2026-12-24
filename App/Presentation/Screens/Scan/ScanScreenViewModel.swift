import Domain
import Foundation
import UIKit

/// The distinct states of the scan screen, derived from the Bluetooth,
/// scanning, discovery, and connection state. The view switches on this
/// single value so each state renders independently of the others.
enum ScanState: Equatable {
    /// Bluetooth is not powered on: the user must enable it first.
    case bluetoothOff
    /// Bluetooth is on, idle, and no device is known yet: the welcome
    /// screen with the pairing steps.
    case welcome
    /// A scan is running and no device has been discovered yet.
    case scanning
    /// At least one device has been discovered: the selection list.
    case deviceList
    /// The BLE link is up (or being established) and the watch pair request
    /// is pending: the user must confirm on both devices until GFDI is
    /// ready.
    case pairing
}

@MainActor
public final class ScanScreenViewModel: ObservableObject {
    @Published var bluetoothState: BluetoothState = .unknown
    @Published var isScanning = false
    @Published var discoveredDevices: [GarminDevice] = []
    @Published var connectedDevice: GarminDevice?
    @Published var connectionState: GarminConnectionState = .disconnected
    @Published var pairingState = GarminPairingState()
    @Published var errorMessage: String?
    @Published var hasLastKnownDevice = false

    private let stateUseCase: ScanStateUseCaseProtocol
    private let startScanningUseCase: StartScanningUseCaseProtocol
    private let stopScanningUseCase: StopScanningUseCaseProtocol
    private let startPairingUseCase: StartGarminPairingUseCaseProtocol
    private let confirmPairingUseCase: ConfirmGarminPairingUseCaseProtocol
    private let disconnectUseCase: DisconnectGarminDeviceUseCaseProtocol
    private let reconnectLastDeviceUseCase: ReconnectLastDeviceUseCaseProtocol
    /// Structured subscriptions to the state streams; cancelled with the
    /// view model. Each loop body writes `@Published` state, so the tasks
    /// keep the inherited Main-actor entry.
    private var stateTasks: [Task<Void, Never>] = []
    /// Whether the scan screen is currently presented; the lifecycle
    /// decisions below are gated on it so background state changes do not
    /// start or stop scanning.
    private var isScreenActive = false

    public init(
        stateUseCase: ScanStateUseCaseProtocol,
        startScanningUseCase: StartScanningUseCaseProtocol,
        stopScanningUseCase: StopScanningUseCaseProtocol,
        startPairingUseCase: StartGarminPairingUseCaseProtocol,
        confirmPairingUseCase: ConfirmGarminPairingUseCaseProtocol,
        disconnectUseCase: DisconnectGarminDeviceUseCaseProtocol,
        reconnectLastDeviceUseCase: ReconnectLastDeviceUseCaseProtocol
    ) {
        self.stateUseCase = stateUseCase
        self.startScanningUseCase = startScanningUseCase
        self.stopScanningUseCase = stopScanningUseCase
        self.startPairingUseCase = startPairingUseCase
        self.confirmPairingUseCase = confirmPairingUseCase
        self.disconnectUseCase = disconnectUseCase
        self.reconnectLastDeviceUseCase = reconnectLastDeviceUseCase
        let state = stateUseCase.execute()
        stateTasks.append(Task { [weak self] in
            for await value in state.bluetoothState {
                guard let self else { break }
                self.bluetoothState = value
                // Auto-start scanning when Bluetooth powers on while the
                // screen is presented.
                if self.isScreenActive && value == .poweredOn {
                    await self.startScanningUseCase.execute()
                }
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in state.isScanning {
                self?.isScanning = value
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in state.discoveredDevices {
                self?.discoveredDevices = value
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in state.connectedDevice {
                guard let self else { break }
                self.connectedDevice = value
                // Restart scanning when the connection drops while the
                // screen is presented.
                if self.isScreenActive && value == nil {
                    await self.startScanningUseCase.execute()
                }
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in state.connectionState {
                self?.connectionState = value
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in state.pairingState {
                self?.pairingState = value
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in state.error {
                self?.errorMessage = value.map { $0.localizedMessage }
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in state.hasLastKnownDevice {
                self?.hasLastKnownDevice = value
            }
        })
    }

    /// Called when the scan screen appears.
    func appear() {
        isScreenActive = true
    }

    /// The current scan state, derived from Bluetooth, connection, pairing,
    /// scanning, and discovery state. Bluetooth-off wins over every other
    /// state; an active pairing flow (or a connecting/pairing connection, as
    /// a defensive fallback) wins over the device list, scanning, and idle.
    var scanState: ScanState {
        guard bluetoothState == .poweredOn else { return .bluetoothOff }
        if pairingState.phase.showsPairingUI || connectionState == .connecting || connectionState == .pairing {
            return .pairing
        }
        if !discoveredDevices.isEmpty { return .deviceList }
        if isScanning { return .scanning }
        return .welcome
    }

    /// Called when the scan screen disappears: cancels an active pairing
    /// flow first (it disconnects when a connection was requested and resets
    /// a stale askBond flow; dismissing after `.connected` — phase
    /// `initialized` — must not disconnect), then stops scanning and
    /// reconnects to the last known device when a scan was running without
    /// a connection.
    func disappear() {
        isScreenActive = false
        if pairingState.phase.showsPairingUI {
            cancelPairing()
        }
        let wasScanning = isScanning
        stopScanning()
        if connectedDevice == nil && wasScanning && hasLastKnownDevice {
            reconnectToLastDevice()
        }
    }

    func startScanning() {
        let useCase = startScanningUseCase
        Task { @concurrent in
            await useCase.execute()
        }
    }

    func stopScanning() {
        let useCase = stopScanningUseCase
        Task { @concurrent in
            await useCase.execute()
        }
    }

    /// Device-list tap: enters the bond-ask phase of the stepped pairing
    /// flow (pairing is mandatory on explicit selection).
    func connect(to device: GarminDevice) {
        let useCase = startPairingUseCase
        Task { @concurrent in
            await useCase.execute(to: device)
        }
    }

    /// The single "Pair" action of the bond-ask phase: proceeds to
    /// connecting.
    func confirmPairing() {
        let useCase = confirmPairingUseCase
        Task { @concurrent in
            await useCase.execute()
        }
    }

    /// Cancels the ongoing connect/pairing: disconnects from the watch so
    /// the screen returns to scanning.
    func cancelPairing() {
        let useCase = disconnectUseCase
        Task { @concurrent in
            await useCase.execute()
        }
    }

    func reconnectToLastDevice() {
        let useCase = reconnectLastDeviceUseCase
        Task { @concurrent in
            await useCase.execute()
        }
    }

    func dismissError() {
        errorMessage = nil
    }

    /// Opens the Settings app to this app's page. iOS does not expose a
    /// deep link to the Bluetooth pane, so the user turns Bluetooth on
    /// from Settings.
    func openSettings() {
        guard let settingsURL = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(settingsURL)
    }
}
