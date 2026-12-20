import Combine

// sourcery: AutoMockable
@MainActor
protocol LiveMetricsRepository: AnyObject {
    var snapshot: AnyPublisher<LiveMetricsSnapshot?, Never> { get }
    var isActive: AnyPublisher<Bool, Never> { get }
    /// Metrics the watch rejected at registration; their rows stay hidden.
    var unsupportedMetrics: AnyPublisher<Set<LiveMetric>, Never> { get }

    func start()
    func stop()
}
