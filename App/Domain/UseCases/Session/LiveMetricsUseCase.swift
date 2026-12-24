import Foundation

/// The live-metrics streams of a ``LiveMetricsRepository``, exposed as a
/// single snapshot so a consumer subscribes once.
public struct LiveMetricsStateSnapshot {
    public let snapshot: AsyncStream<LiveMetricsSnapshot?>
    public let isActive: AsyncStream<Bool>
    /// Metrics the watch rejected at registration; their rows stay hidden.
    public let unsupportedMetrics: AsyncStream<Set<LiveMetric>>
}

// sourcery: AutoMockable
public protocol LiveMetricsUseCaseProtocol: Sendable {
    func execute() -> LiveMetricsStateSnapshot
    func start() async
    func stop() async
}

// sourcery: AutoMockable
public struct LiveMetricsUseCase: LiveMetricsUseCaseProtocol {
    private let repository: any LiveMetricsRepository

    public init(repository: any LiveMetricsRepository) {
        self.repository = repository
    }

    public func execute() -> LiveMetricsStateSnapshot {
        LiveMetricsStateSnapshot(
            snapshot: repository.snapshot,
            isActive: repository.isActive,
            unsupportedMetrics: repository.unsupportedMetrics
        )
    }

    public func start() async {
        await repository.start()
    }

    public func stop() async {
        await repository.stop()
    }
}
