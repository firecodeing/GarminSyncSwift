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
    /// The in-place bond wait ran past its bound: ask for a reconnect so the
    /// stored bond re-encrypts the link on a fresh connection (iOS stores the
    /// bond but does not re-encrypt the existing plaintext link). The
    /// connection keeps waiting in place with `delay` when the reconnect is
    /// denied.
    case reconnect(delay: TimeInterval)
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
/// delay and has NO attempt cap. iOS stores the bond on acceptance but does
/// NOT re-encrypt the existing plaintext link, so the in-place wait is
/// bounded: once the wait runs past `inPlaceWaitBound`, the probe asks for a
/// reconnect (`.reconnect`) so the stored bond re-encrypts the link on a
/// fresh connection. A denied reconnect (the one-per-device gate is already
/// consumed) keeps the connection waiting in place — only the 60s deadline
/// bounds the wait, so the user has the full pairing window to accept the
/// dialog on phone and watch (pairing may also complete silently via Just
/// Works).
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
    /// Default bound for the in-place bond wait before the probe asks for a
    /// reconnect: 18s, so the first connection drops the plaintext link at
    /// most once mid-dialog and the reconnected connection's own wait runs
    /// uncapped to the deadline.
    public static let defaultInPlaceWaitBound: TimeInterval = 18

    private let characteristics: [UUID]
    private let retryDelays: [TimeInterval]
    private let deadline: TimeInterval
    private let inPlaceWaitBound: TimeInterval
    private let startDate: Date
    private var index = 0
    /// The characteristic frozen as bond target once a read fails with
    /// insufficient security (iOS pairing was triggered).
    public private(set) var bondTarget: UUID?
    /// When the bond target froze (the pairing trigger); the in-place wait
    /// bound is measured from here.
    public private(set) var triggerDate: Date?
    /// Number of bond-wait retries scheduled so far (for logs); uncapped.
    public private(set) var bondAttempts = 0
    private var terminal = false

    public init(
        characteristics: [UUID],
        retryDelays: [TimeInterval] = Self.defaultRetryDelays,
        deadline: TimeInterval = Self.defaultDeadline,
        inPlaceWaitBound: TimeInterval = Self.defaultInPlaceWaitBound,
        startDate: Date = Date()
    ) {
        precondition(!characteristics.isEmpty, "characteristics must contain at least one UUID")
        precondition(!retryDelays.isEmpty, "retryDelays must contain at least one delay")
        precondition(inPlaceWaitBound > 0, "inPlaceWaitBound must be positive")
        self.characteristics = characteristics
        self.retryDelays = retryDelays
        self.deadline = deadline
        self.inPlaceWaitBound = inPlaceWaitBound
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
    /// (with backoff), ask for a reconnect once the in-place wait bound
    /// expired, report the bond established, fall back to the handshake,
    /// report the failure, or ignore a late/duplicate record.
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
                // attempt cap. Past the 60s deadline the probe fails; past
                // the in-place wait bound it asks for a reconnect so the
                // stored bond re-encrypts the link on a fresh connection;
                // otherwise it keeps waiting in place.
                guard date.timeIntervalSince(startDate) <= deadline else {
                    terminal = true
                    return .failed(reason: "bond wait exceeded the \(deadline)s deadline")
                }
                bondAttempts += 1
                if let triggerDate, date.timeIntervalSince(triggerDate) > inPlaceWaitBound {
                    return .reconnect(delay: backoffDelay())
                }
                return .awaitBond(characteristic: characteristic, delay: backoffDelay())
            }
            // The insufficient-security read triggers the iOS pairing
            // dialog: freeze this characteristic as the bond target.
            bondTarget = characteristic
            triggerDate = date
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
