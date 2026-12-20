import Combine
import Foundation

@MainActor
protocol LiveSessionUseCaseProtocol {
    var isActive: AnyPublisher<Bool, Never> { get }

    func start()
    func stop()
}

@MainActor
struct LiveSessionUseCase: LiveSessionUseCaseProtocol {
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
