import Combine

@MainActor
protocol LiveMetricsRepository: AnyObject {
    var snapshot: AnyPublisher<LiveMetricsSnapshot?, Never> { get }
    var isActive: AnyPublisher<Bool, Never> { get }

    func start()
    func stop()
}
