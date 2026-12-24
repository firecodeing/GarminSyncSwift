import Foundation

/// The live metrics state streams of the data device: the latest snapshot,
/// the active state, and the metrics the watch rejected at registration.
public struct LiveMetricsState {
    public let snapshot: AsyncStream<LiveMetricsSnapshot?>
    public let isActive: AsyncStream<Bool>
    public let unsupportedMetrics: AsyncStream<Set<LiveMetric>>

    public init(
        snapshot: AsyncStream<LiveMetricsSnapshot?>,
        isActive: AsyncStream<Bool>,
        unsupportedMetrics: AsyncStream<Set<LiveMetric>>
    ) {
        self.snapshot = snapshot
        self.isActive = isActive
        self.unsupportedMetrics = unsupportedMetrics
    }
}

// sourcery: AutoMockable
public protocol LiveMetricsUseCaseProtocol: Sendable {
    func execute() -> LiveMetricsState
    func start() async
    func stop() async
}

// sourcery: AutoMockable
/// Thin use case over the live metrics repository: the presentation layer
/// never references a repository protocol directly.
public struct LiveMetricsUseCase: LiveMetricsUseCaseProtocol {
    private let repository: any LiveMetricsRepository

    public init(repository: any LiveMetricsRepository) {
        self.repository = repository
    }

    public func execute() -> LiveMetricsState {
        LiveMetricsState(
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
