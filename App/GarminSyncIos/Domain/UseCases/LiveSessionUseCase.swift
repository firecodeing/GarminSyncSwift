import Combine
import Foundation

@MainActor
protocol LiveSessionUseCase {
    var isActive: AnyPublisher<Bool, Never> { get }

    func start()
    func stop()
}

@MainActor
struct LiveSession: LiveSessionUseCase {
    private let repository: LiveMetricsRepository

    init(repository: LiveMetricsRepository) {
        self.repository = repository
    }

    var isActive: AnyPublisher<Bool, Never> {
        repository.isActive
    }

    func start() {
        repository.start()
    }

    func stop() {
        repository.stop()
    }
}
