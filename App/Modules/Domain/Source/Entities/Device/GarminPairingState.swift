import Foundation

/// Garmin-only steps of the stepped pairing flow (Bond → Connect →
/// Initialize). The Associate step is Android-only and is omitted on iOS.
public enum GarminPairingStep: Hashable, Sendable {
    case bond
    case connect
    case initialize
}

/// Status of a single pairing step.
public enum GarminPairingStepStatus: Hashable, Sendable {
    case pending
    case active
    case done
    /// Direct-connect paths (reconnect, adopt, background sync) seed the
    /// Bond step as skipped — no UI. The explicit device-list flow never
    /// produces it: pairing is mandatory there.
    case skipped
    case failed
}

/// Phase of the stepped pairing flow, mapped from the Gadgetbridge pairing
/// state machine (AskBond → `askBond`, Connecting → `connecting`,
/// Initializing → `initializing`, Initialized → `initialized`, Failed →
/// `failed`). `idle` when no flow is active.
public enum GarminPairingPhase: Hashable, Sendable {
    case idle
    case askBond
    case connecting
    case initializing
    case initialized
    case failed(message: String?)

    /// Whether the pairing UI should be shown: the flow is in the bond-ask,
    /// connecting, or initializing phase. `.initialized` (connected) and
    /// `.failed` do not show it.
    public var showsPairingUI: Bool {
        switch self {
        case .askBond, .connecting, .initializing:
            return true
        case .idle, .initialized, .failed:
            return false
        }
    }

    /// Whether a new pairing flow may start: only from `idle` or a retained
    /// `failed` phase.
    public var allowsNewFlow: Bool {
        switch self {
        case .idle, .failed:
            return true
        case .askBond, .connecting, .initializing, .initialized:
            return false
        }
    }
}

/// Stepped Garmin pairing state: the current phase plus the per-step
/// statuses. A pure value type — the repository drives the transitions on
/// the BLE delegate queue and publishes every change through the
/// `pairingState` stream, alongside the unchanged coarse
/// `GarminConnectionState`.
public struct GarminPairingState: Equatable, Sendable {
    public var phase: GarminPairingPhase = .idle
    public var steps: [GarminPairingStep: GarminPairingStepStatus] = [:]

    public init() {}

    /// Returns a copy with one step's status updated.
    public func withStep(_ step: GarminPairingStep, status: GarminPairingStepStatus) -> GarminPairingState {
        var copy = self
        copy.steps[step] = status
        return copy
    }

    /// Returns a copy with the phase updated.
    public func withPhase(_ phase: GarminPairingPhase) -> GarminPairingState {
        var copy = self
        copy.phase = phase
        return copy
    }

    /// Returns a copy with every currently active step failed (done,
    /// skipped, and pending steps are untouched). Used when the flow fails
    /// during the GFDI-ready wait: the Initialize step and the Bond step
    /// (while active) fail.
    public func failActiveSteps() -> GarminPairingState {
        var copy = self
        for (step, status) in steps where status == .active {
            copy.steps[step] = .failed
        }
        return copy
    }
}
