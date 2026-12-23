public protocol RequestHealthKitAuthorizationUseCaseProtocol: Sendable {
    func execute() async throws
}

public struct RequestHealthKitAuthorizationUseCase: RequestHealthKitAuthorizationUseCaseProtocol {
    private let repository: HealthKitRepository

    public init(repository: HealthKitRepository) {
        self.repository = repository
    }

    public func execute() async throws {
        try await repository.requestAuthorization()
    }
}
