import Foundation

/// One pairing-handshake operation with its own retry budget.
///
/// The watch requires an encrypted link for its ML characteristics: the
/// notify-enable and the initial close-all-services write fail with
/// "insufficient authentication" until iOS completes pairing. Each operation
/// is tracked independently, so one operation's budget is never consumed by
/// the other's failures.
public enum PairingRetryOperation: Hashable, Sendable {
    /// Enabling notifications on a characteristic.
    case notifications(characteristic: UUID)
    /// The initial close-all-services write that starts the GFDI handshake.
    case closeAllServicesWrite
}

/// The outcome of one attempt of a ``PairingRetryOperation``.
///
/// The CoreBluetooth error classification (which errors count as
/// insufficient-security) happens in the connection, not here, keeping this
/// type Foundation-only and CoreBluetooth-free.
public enum PairingRetryOutcome: Equatable, Sendable {
    case success
    case insufficientSecurity
}

/// The decision ``PairingRetryState.record(operation:outcome:at:)`` returns.
public enum PairingRetryAction: Equatable, Sendable {
    /// Schedule the operation again after `delay` seconds.
    case retry(operation: PairingRetryOperation, delay: TimeInterval)
    /// The operation succeeded; late or duplicate callbacks are ignored.
    case completed
    /// The retry budget is exhausted; the operation has failed.
    case failed(reason: String)
    /// The pairing deadline passed while a retry was pending.
    case deadlineExceeded
    /// A late or duplicate callback for an already settled operation.
    case ignored
}

/// Per-operation retry budgets for the pairing handshake.
///
/// A value type confined to the BLE delegate queue by
/// ``GarminPeripheralConnection``: every `record` call and every retry timer
/// runs on that queue, so no synchronization is needed here.
///
/// Budgets default to three retries per operation with backoff 1s/2s/4s and a
/// 60s hard deadline, aligned with the repository's pairing timeout.
public struct PairingRetryState: Sendable {
    /// Default number of retries allowed per operation.
    public static let defaultMaxAttempts = 3
    /// Default backoff between retries: 1s, 2s, 4s.
    public static let defaultRetryDelays: [TimeInterval] = [1, 2, 4]
    /// Default hard deadline for the pairing handshake, aligned with the
    /// repository's 60s pairing timeout.
    public static let defaultDeadline: TimeInterval = 60

    private struct Track: Sendable {
        var attempts = 0
        var completed = false
        var failed = false
    }

    private var tracks: [PairingRetryOperation: Track] = [:]
    private let maxAttempts: Int
    private let retryDelays: [TimeInterval]
    private let deadline: TimeInterval
    private let startDate: Date

    public init(
        maxAttempts: Int = Self.defaultMaxAttempts,
        retryDelays: [TimeInterval] = Self.defaultRetryDelays,
        deadline: TimeInterval = Self.defaultDeadline,
        startDate: Date = Date()
    ) {
        precondition(maxAttempts >= 1, "maxAttempts must be at least 1")
        precondition(!retryDelays.isEmpty, "retryDelays must contain at least one delay")
        self.maxAttempts = maxAttempts
        self.retryDelays = retryDelays
        self.deadline = deadline
        self.startDate = startDate
    }

    /// Number of failed attempts recorded so far for `operation` (for logs).
    public func attempts(for operation: PairingRetryOperation) -> Int {
        tracks[operation]?.attempts ?? 0
    }

    /// Records the outcome of one attempt of `operation`.
    ///
    /// Returns what to do next: schedule a retry after the backoff delay,
    /// mark the operation completed, report the failure (retry budget or
    /// deadline exhausted), or ignore a late/duplicate callback.
    public mutating func record(
        operation: PairingRetryOperation,
        outcome: PairingRetryOutcome,
        at date: Date = Date()
    ) -> PairingRetryAction {
        var track = tracks[operation] ?? Track()
        if track.completed || track.failed {
            return .ignored
        }
        switch outcome {
        case .success:
            // A success always completes the operation, even past the
            // deadline: the operation did succeed.
            track.completed = true
            tracks[operation] = track
            return .completed
        case .insufficientSecurity:
            if date.timeIntervalSince(startDate) > deadline {
                track.failed = true
                tracks[operation] = track
                return .deadlineExceeded
            }
            track.attempts += 1
            if track.attempts > maxAttempts {
                track.failed = true
                tracks[operation] = track
                return .failed(reason: "retry budget exhausted after \(track.attempts) attempts")
            }
            let delayIndex = min(track.attempts - 1, retryDelays.count - 1)
            tracks[operation] = track
            return .retry(operation: operation, delay: retryDelays[delayIndex])
        }
    }
}
