import Domain
import Foundation
import UIKit

/// One discovered-device row, fully formatted for rendering: the view
/// keeps only the render-time signal tint.
struct ScannedDeviceRow: Equatable {
    let name: String
    let idText: String
    let signalText: String
    let rssi: Int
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

    /// Whether the Bluetooth-powered-on gate applies to ``scanState`` and
    /// ``pairingPresentation``. Defaults to the device behavior; on the
    /// simulator the gate is bypassed so the scan/pairing UI stays
    /// explorable without Bluetooth hardware (CoreBluetooth never reports
    /// `.poweredOn` there). Tests pin it explicitly so the bluetooth-off
    /// contract is exercised deterministically instead of depending on the
    /// build environment.
    var isBluetoothGateActive: Bool = {
        #if targetEnvironment(simulator)
        false
        #else
        true
        #endif
    }()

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
    /// scanning, and discovery state — the mapping lives in
    /// ``ScanScreenPresenter``.
    var scanState: ScanState {
        presenter.scanState
    }

    /// The pairing UI presentation for the current phase and connection
    /// state — the mapping lives in ``ScanScreenPresenter``. `nil` when
    /// no pairing UI applies.
    var pairingPresentation: PairingPresentation? {
        presenter.pairingPresentation
    }

    /// The pure state-to-presentation mapping of the current inputs.
    private var presenter: ScanScreenPresenter {
        ScanScreenPresenter(
            bluetoothState: bluetoothState,
            pairingState: pairingState,
            connectionState: connectionState,
            isScanning: isScanning,
            hasDiscoveredDevices: !discoveredDevices.isEmpty,
            isBluetoothGateActive: isBluetoothGateActive
        )
    }

    /// The device-list heading's found-count text.
    var discoveredCountText: String {
        String(localized: "\(discoveredDevices.count) devices found")
    }

    /// A discovered device's display name, falling back to the localized
    /// "Unknown Device" when the advertisement carried no name.
    func displayName(for device: GarminDevice) -> String {
        device.name ?? String(localized: "Unknown Device")
    }

    /// A discovered device's signal-strength badge: the localized
    /// "%d dBm" text tinted by the signal-strength zone.
    func signalBadge(for device: GarminDevice) -> StatusBadge {
        let text = String(
            format: NSLocalizedString("%d dBm", comment: "Discovered device signal strength"),
            device.rssi
        )
        return StatusBadge(
            text: text,
            tint: SignalStrengthMapper.pillTint(for: device.rssi)
        )
    }

    /// Whether the BLE link is up: the view observes this instead of
    /// deciding `connectionState == .connected` itself (drives the
    /// auto-dismiss of the scan screen).
    var isConnectionReady: Bool {
        connectionState == .connected
    }

    /// The discovered devices as fully formatted rows; the view renders
    /// these instead of reading `GarminDevice` fields itself.
    var deviceRows: [ScannedDeviceRow] {
        discoveredDevices.map { device in
            ScannedDeviceRow(
                name: device.name ?? String(localized: "Unknown Device"),
                idText: device.id.uuidString,
                signalText: String(format: NSLocalizedString("%d dBm", comment: ""), device.rssi),
                rssi: device.rssi
            )
        }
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
    /// flow (pairing is mandatory on explicit selection). Resolves the
    /// tapped row back to the discovered device.
    func connect(toRow row: ScannedDeviceRow) {
        guard let device = discoveredDevices.first(where: { $0.id.uuidString == row.idText }) else { return }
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

    /// The error alert message; the alert only presents while a message
    /// is set, so the empty fallback lives here, out of the view.
    var errorAlertMessage: String {
        errorMessage ?? ""
    }

    /// Opens the Settings app to this app's page. iOS does not expose a
    /// deep link to the Bluetooth pane, so the user turns Bluetooth on
    /// from Settings.
    func openSettings() {
        guard let settingsURL = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(settingsURL)
    }
}
