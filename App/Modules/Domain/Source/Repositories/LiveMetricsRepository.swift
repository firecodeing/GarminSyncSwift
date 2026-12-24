import Foundation

// sourcery: AutoMockable
/// Live metrics contract. State is exposed as async streams (thread-safe
/// yield from the BLE delegate queue) instead of Combine publishers;
/// `start`/`stop` are `async` and hop to the BLE delegate queue.
public protocol LiveMetricsRepository: AnyObject, Sendable {
    var snapshot: AsyncStream<LiveMetricsSnapshot?> { get }
    var isActive: AsyncStream<Bool> { get }
    /// Metrics the watch rejected at registration; their rows stay hidden.
    var unsupportedMetrics: AsyncStream<Set<LiveMetric>> { get }

    func start() async
    func stop() async
}
