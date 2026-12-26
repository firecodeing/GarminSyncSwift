import Foundation
import Synchronization

/// Multicasts a state value to async-stream subscribers (replay semantics,
/// like the replaced `CurrentValueSubject`): every new subscriber immediately
/// receives the current value.
///
/// Writes can happen on any thread (the BLE delegate queue, the persistence
/// actor, a background executor), so the current value and the continuation
/// registry are guarded by a mutex; yields are thread-safe, and a yield after
/// the stream is cancelled is a no-op.
public final class StreamState<Value: Sendable>: Sendable {
    private struct Registry: Sendable {
        var current: Value
        var continuations: [UUID: AsyncStream<Value>.Continuation] = [:]
    }

    private let mutex: Mutex<Registry>

    public init(_ current: Value) {
        mutex = Mutex(Registry(current: current))
    }

    public var value: Value {
        get { mutex.withLock { $0.current } }
        set {
            mutex.withLock {
                $0.current = newValue
                for continuation in $0.continuations.values {
                    continuation.yield(newValue)
                }
            }
        }
    }

    public var stream: AsyncStream<Value> {
        AsyncStream { continuation in
            mutex.withLock {
                $0.continuations[UUID()] = continuation
                continuation.yield($0.current)
            }
        }
    }
}

/// Multicasts events to async-stream subscribers (passthrough semantics,
/// like the replaced `PassthroughSubject`: no current value is replayed to
/// new subscribers). Yields are thread-safe from any thread; a yield after
/// the stream is cancelled is a no-op.
public final class EventStream<Value: Sendable>: Sendable {
    private let mutex = Mutex<[UUID: AsyncStream<Value>.Continuation]>([:])

    public init() {}

    public func yield(_ value: Value) {
        mutex.withLock { storage in
            for continuation in storage.values {
                continuation.yield(value)
            }
        }
    }

    public var stream: AsyncStream<Value> {
        AsyncStream { continuation in
            mutex.withLock { $0[UUID()] = continuation }
        }
    }
}
