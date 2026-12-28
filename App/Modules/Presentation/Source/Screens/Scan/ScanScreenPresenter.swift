import Domain
import Foundation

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

/// Everything the pairing UI needs to render, derived from the pairing
/// phase and the connection state. `nil` means no pairing UI; `scanState`
/// is `.pairing` exactly when this is non-`nil`, so the pairing state can
/// never render blank. All strings are localized here, in the presenter.
struct PairingPresentation: Equatable {
    let title: String
    let subtitle: String
    /// One step line, or `nil` for terminal phases.
    let stepText: String?
    let showsPairButton: Bool
    let showsCancelButton: Bool
}

/// Pure presentation mapping of the scan screen: the scan state and the
/// pairing UI derived from the Bluetooth, pairing, connection and
/// discovery state. The view model exposes these through its
/// `scanState`/`pairingPresentation` properties; the state rules live
/// here so they are testable without the view model.
struct ScanScreenPresenter {
    let bluetoothState: BluetoothState
    let pairingState: GarminPairingState
    let connectionState: GarminConnectionState
    let isScanning: Bool
    let hasDiscoveredDevices: Bool
    /// Whether the Bluetooth-powered-on gate applies. Defaults to the
    /// device behavior; on the simulator the gate is bypassed so the
    /// scan/pairing UI stays explorable without Bluetooth hardware.
    let isBluetoothGateActive: Bool

    /// The current scan state, derived from Bluetooth, connection,
    /// pairing, scanning, and discovery state. Bluetooth-off wins over
    /// every other state; a pairing presentation wins over the device
    /// list, scanning, and idle. `.pairing` iff `pairingPresentation
    /// != nil`, so the pairing state never renders blank.
    var scanState: ScanState {
        // The simulator has no Bluetooth hardware: CoreBluetooth never
        // reports .poweredOn there, which would pin the screen on
        // .bluetoothOff. The gate is bypassed there by default so the
        // scan/pairing UI stays explorable; tests pin it explicitly.
        if isBluetoothGateActive, bluetoothState != .poweredOn { return .bluetoothOff }
        if pairingPresentation != nil { return .pairing }
        if hasDiscoveredDevices { return .deviceList }
        if isScanning { return .scanning }
        return .welcome
    }

    /// The pairing UI presentation for the current phase and connection
    /// state, per the state-to-screen mapping (first match wins): the
    /// bond-ask prompt, the connecting/initializing progress, the
    /// reconnect progress (phase idle while the connection is
    /// reconnecting), the connected confirmation (phase initialized
    /// **or** connection connected), or the failure while the connection
    /// still lags (phase failed while the link is down — or not lagging
    /// — falls through to the discovery state so there is no stuck
    /// pairing screen). `nil` when no pairing UI applies, including
    /// while Bluetooth is off.
    var pairingPresentation: PairingPresentation? {
        // Identical gate as `scanState`: both checks must stay in sync so
        // `scanState == .pairing` iff `pairingPresentation != nil`
        // on every platform.
        if isBluetoothGateActive, bluetoothState != .poweredOn { return nil }
        switch pairingState.phase {
        case .askBond:
            return PairingPresentation(
                title: String(localized: "Pair with your watch?"),
                subtitle: String(
                    // swiftlint:disable:next line_length long localized string
                    localized: "Pairing is required to sync with this watch. iOS shows a system pair request on your iPhone when the connection is secured."
                ),
                stepText: String(localized: "Waiting for pairing confirmation"),
                showsPairButton: true,
                showsCancelButton: true
            )
        case .connecting:
            return PairingPresentation(
                title: String(localized: "Connecting to your watch"),
                subtitle: String(localized: "Keep your Garmin watch nearby"),
                stepText: String(localized: "Connecting to watch"),
                showsPairButton: false,
                showsCancelButton: true
            )
        case .initializing:
            return PairingPresentation(
                title: String(localized: "Confirm the pair request"),
                subtitle: String(
                    localized: "Confirm the pair request on your iPhone and the watch screen."
                ),
                stepText: String(localized: "Initializing connection"),
                showsPairButton: false,
                showsCancelButton: true
            )
        case .idle:
            // The phase is idle while the connection is still being
            // established (connecting/pairing) or reconnecting: show the
            // matching progress instead of the welcome or device list.
            switch connectionState {
            case .connecting, .pairing:
                return PairingPresentation(
                    title: String(localized: "Connecting to your watch"),
                    subtitle: String(localized: "Keep your Garmin watch nearby"),
                    stepText: String(localized: "Connecting to watch"),
                    showsPairButton: false,
                    showsCancelButton: true
                )
            case .reconnecting:
                return PairingPresentation(
                    title: String(localized: "Connecting to your watch"),
                    subtitle: String(localized: "Keep your Garmin watch nearby"),
                    stepText: String(localized: "Reconnecting to watch"),
                    showsPairButton: false,
                    showsCancelButton: true
                )
            case .connected:
                return connectedPresentation
            case .disconnected:
                return nil
            }
        case .initialized:
            // GFDI ready: the connected confirmation. Transient — the
            // screen exits via the auto-dismiss on `.connected` or the
            // registration flip to the tabs.
            return connectedPresentation
        case .failed(let message):
            switch connectionState {
            case .connected:
                // First match: a connected link shows the connected
                // confirmation even while the phase still reads failed.
                return connectedPresentation
            case .connecting, .pairing:
                // The flow failed while the connection still lags: show
                // the failure; the error alert also presents via the
                // error stream.
                return PairingPresentation(
                    title: String(localized: "Pairing failed"),
                    subtitle: message
                        ?? String(
                            // swiftlint:disable:next line_length long localized string
                            localized: "The pair request was not confirmed on your iPhone or the watch. Try selecting the watch again."
                        ),
                    stepText: nil,
                    showsPairButton: false,
                    showsCancelButton: true
                )
            case .disconnected, .reconnecting:
                // The flow failed and the link is down (or a reconnect is
                // running): fall through to the discovery state; the error
                // alert presents the failure, so there is no stuck pairing
                // screen.
                return nil
            }
        }
    }

    /// The connected confirmation shared by the `.initialized` phase and
    /// the `.connected` link state.
    private var connectedPresentation: PairingPresentation {
        PairingPresentation(
            title: String(localized: "Connected"),
            subtitle: String(localized: "Your watch is ready to sync"),
            stepText: nil,
            showsPairButton: false,
            showsCancelButton: false
        )
    }
}
