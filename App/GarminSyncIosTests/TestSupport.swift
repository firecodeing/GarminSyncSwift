import Foundation
import Synchronization
@testable import GarminSyncIos

/// Reads the current value of a replaying state stream: every subscription
/// immediately receives the current value, so this returns it
/// deterministically.
func currentValue<T>(of stream: AsyncStream<T>) async -> T? {
    for await value in stream {
        return value
    }
    return nil
}

/// Polls `body` until it holds (about 2 s maximum by default) and returns
/// its final result. Tests use it to await asynchronous stream emissions
/// without blocking the Main actor.
func waitUntil(_ body: () async -> Bool, timeout: Duration = .seconds(2)) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while ContinuousClock.now < deadline {
        if await body() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return await body()
}

/// Test-controlled stream source with a subscription handshake: the test
/// awaits `waitForSubscription()` after creating the system under test and
/// before yielding, so no emission is lost to a subscriber whose
/// subscription task has not registered yet.
///
/// With `replay: true` the source behaves like the app's `StreamState`
/// (every subscriber immediately receives the current value); otherwise it
/// behaves like `EventStream` (passthrough).
final class TestStreamSource<Value: Sendable>: @unchecked Sendable {
    private struct Registry: Sendable {
        var current: Value?
        var continuations: [UUID: AsyncStream<Value>.Continuation] = [:]
        var subscriptionCount = 0
    }

    private let mutex = Mutex<Registry>(Registry())
    private let replay: Bool

    init(replay: Bool = false) {
        self.replay = replay
    }

    var stream: AsyncStream<Value> {
        AsyncStream { continuation in
            mutex.withLock { state in
                state.continuations[UUID()] = continuation
                state.subscriptionCount += 1
                if replay, let current = state.current {
                    continuation.yield(current)
                }
            }
        }
    }

    func yield(_ value: Value) {
        mutex.withLock { state in
            if replay {
                state.current = value
            }
            for continuation in state.continuations.values {
                continuation.yield(value)
            }
        }
    }

    /// Waits until at least one subscriber has registered. Returns false on
    /// timeout (about 2 s).
    func waitForSubscription() async -> Bool {
        await waitUntil {
            self.mutex.withLock { $0.subscriptionCount > 0 }
        }
    }
}

/// Collects every value yielded by a stream into a mutex-protected history,
/// so a test can assert on the emission sequence without data races.
final class StreamCollector<Value: Sendable>: @unchecked Sendable {
    private let mutex = Mutex<[Value]>([])

    func append(_ value: Value) {
        mutex.withLock { $0.append(value) }
    }

    var values: [Value] {
        mutex.withLock { $0 }
    }

    var count: Int {
        mutex.withLock { $0.count }
    }
}

/// Starts a structured task that collects every value of `stream` into
/// `collector`. For replaying state streams the first collected value (the
/// replayed current value) signals that the subscription is established;
/// tests await `collector.count >= 1` before driving the system under test.
func startCollecting<Value: Sendable>(
    _ stream: AsyncStream<Value>,
    into collector: StreamCollector<Value>
) -> Task<Void, Never> {
    Task {
        for await value in stream {
            collector.append(value)
        }
    }
}
