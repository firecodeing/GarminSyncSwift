import Foundation

// sourcery: AutoMockable
public protocol LiveSessionUseCaseProtocol: Sendable {
    var isActive: AsyncStream<Bool> { get }

    func start() async
    func stop() async
}

// sourcery: AutoMockable
public struct LiveSessionUseCase: LiveSessionUseCaseProtocol {
    private let repository: any LiveMetricsRepository

    public init(repository: any LiveMetricsRepository) {
        self.repository = repository
    }

    public var isActive: AsyncStream<Bool> {
        repository.isActive
    }

    public func start() async {
        await repository.start()
    }

    public func stop() async {
        await repository.stop()
    }
}
