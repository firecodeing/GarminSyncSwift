import Foundation

/// The outcome of one probe read, classified by the connection.
///
/// The CoreBluetooth error classification (which errors count as
/// insufficient-security) happens in ``GarminPeripheralConnection``, not
/// here, keeping this type Foundation-only and CoreBluetooth-free.
public enum BondProbeEvent: Equatable, Sendable {
    /// The probe read succeeded and returned `value`.
    case readSucceeded(characteristic: UUID, value: [UInt8])
    /// The probe read failed with insufficient authentication or encryption:
    /// this is the signal that iOS initiated (or should initiate) pairing.
    case readFailedInsufficientSecurity(characteristic: UUID)
    /// The probe read failed for any other reason (for example the user
    /// declined the system pairing dialog).
    case readFailedOther(characteristic: UUID, detail: String)
}

/// The decision ``BondProbeState.record(event:at:)`` returns.
public enum BondProbeAction: Equatable, Sendable {
    /// Issue the next probe read on `characteristic`.
    case readNext(characteristic: UUID)
    /// The read triggered pairing: wait `delay` seconds, then re-read
    /// `characteristic` to check whether the bond completed.
    case awaitBond(characteristic: UUID, delay: TimeInterval)
    /// The bond target read succeeded: the bond is established and the
    /// handshake can start.
    case bondEstablished(characteristic: UUID)
    /// Every probe read succeeded without triggering pairing: no protected
    /// characteristic was found (the watch protects writes only), so the
    /// handshake starts directly.
    case fallbackNoProtectedCharacteristic
    /// The probe failed; the handshake must not start.
    case failed(reason: String)
    /// A late or duplicate record for an already settled probe.
    case ignored
}

/// The bond-trigger probe state machine.
///
/// iOS never initiates pairing from write or subscribe operations: only a
/// READ that fails with insufficient authentication triggers the system
/// pairing dialog. The probe therefore reads the candidate characteristics
/// one at a time; the first insufficient-security failure freezes that
/// characteristic as the bond target, and the probe then waits out the
/// pairing dialog by re-reading it with a backoff that caps at the last
/// delay and has NO attempt cap — only the 60s deadline bounds the wait, so
/// the user has the full pairing window to accept the dialog on phone and
/// watch (pairing may also complete silently via Just Works).
///
/// A value type confined to the BLE delegate queue by
/// ``GarminPeripheralConnection``: every `record` call and every retry timer
/// runs on that queue, so no synchronization is needed here.
public struct BondProbeState: Sendable {
    /// Default backoff between bond-wait retries: 1s, 2s, 4s, then held.
    public static let defaultRetryDelays: [TimeInterval] = [1, 2, 4]
    /// Default hard deadline for the whole probe, aligned with the
    /// repository's 60s pairing timeout.
    public static let defaultDeadline: TimeInterval = 60

    private let characteristics: [UUID]
    private let retryDelays: [TimeInterval]
    private let deadline: TimeInterval
    private let startDate: Date
    private var index = 0
    /// The characteristic frozen as bond target once a read fails with
    /// insufficient security (iOS pairing was triggered).
    public private(set) var bondTarget: UUID?
    /// Number of bond-wait retries scheduled so far (for logs); uncapped.
    public private(set) var bondAttempts = 0
    private var terminal = false

    public init(
        characteristics: [UUID],
        retryDelays: [TimeInterval] = Self.defaultRetryDelays,
        deadline: TimeInterval = Self.defaultDeadline,
        startDate: Date = Date()
    ) {
        precondition(!characteristics.isEmpty, "characteristics must contain at least one UUID")
        precondition(!retryDelays.isEmpty, "retryDelays must contain at least one delay")
        self.characteristics = characteristics
        self.retryDelays = retryDelays
        self.deadline = deadline
        self.startDate = startDate
    }

    /// Whether `uuid` is one of the probe characteristics.
    public func contains(_ uuid: UUID) -> Bool {
        characteristics.contains(uuid)
    }

    /// The characteristic the current probe read targets, or nil once the
    /// probe has settled.
    public var currentCharacteristic: UUID? {
        guard !terminal else { return nil }
        if let bondTarget {
            return bondTarget
        }
        return index < characteristics.count ? characteristics[index] : nil
    }

    /// Records the outcome of one probe read.
    ///
    /// Returns what to do next: issue the next read, wait out the bond
    /// (with backoff), report the bond established, fall back to the
    /// handshake, report the failure, or ignore a late/duplicate record.
    public mutating func record(event: BondProbeEvent, at date: Date = Date()) -> BondProbeAction {
        guard !terminal else { return .ignored }
        switch event {
        case .readSucceeded(let characteristic, _):
            if characteristic == bondTarget {
                // The bond target read succeeded: pairing completed.
                terminal = true
                return .bondEstablished(characteristic: characteristic)
            }
            return advance()
        case .readFailedInsufficientSecurity(let characteristic):
            if characteristic == bondTarget {
                // Bond wait: the backoff caps at the last delay with no
                // attempt cap; only the deadline bounds the wait.
                guard date.timeIntervalSince(startDate) <= deadline else {
                    terminal = true
                    return .failed(reason: "bond wait exceeded the \(deadline)s deadline")
                }
                bondAttempts += 1
                return .awaitBond(characteristic: characteristic, delay: backoffDelay())
            }
            // The insufficient-security read triggers the iOS pairing
            // dialog: freeze this characteristic as the bond target.
            bondTarget = characteristic
            bondAttempts = 1
            return .awaitBond(characteristic: characteristic, delay: backoffDelay())
        case .readFailedOther(let characteristic, let detail):
            if characteristic == bondTarget {
                // The read on the bond target was refused outright (for
                // example the user declined the pairing dialog): fail
                // immediately instead of waiting out the deadline.
                terminal = true
                return .failed(reason: "read failed on bond target: \(detail)")
            }
            // Log-and-advance: an unrelated read failure must not block the
            // remaining probe characteristics.
            return advance()
        }
    }

    /// Advances past the current characteristic after a non-frozen read
    /// settled (success or unrelated error).
    private mutating func advance() -> BondProbeAction {
        index += 1
        guard index < characteristics.count else {
            terminal = true
            return .fallbackNoProtectedCharacteristic
        }
        return .readNext(characteristic: characteristics[index])
    }

    /// Backoff for the bond wait: 1s/2s/4s, then held at the last delay with
    /// no attempt cap.
    private func backoffDelay() -> TimeInterval {
        retryDelays[min(bondAttempts - 1, retryDelays.count - 1)]
    }
}
