import Foundation

// sourcery: AutoMockable
protocol LiveSessionUseCaseProtocol: Sendable {
    var isActive: AsyncStream<Bool> { get }

    func start() async
    func stop() async
}

// sourcery: AutoMockable
struct LiveSessionUseCase: LiveSessionUseCaseProtocol {
    private let repository: any LiveMetricsRepository

    init(repository: any LiveMetricsRepository) {
        self.repository = repository
    }

    var isActive: AsyncStream<Bool> {
        repository.isActive
    }

    func start() async {
        await repository.start()
    }

    func stop() async {
        await repository.stop()
    }
}
