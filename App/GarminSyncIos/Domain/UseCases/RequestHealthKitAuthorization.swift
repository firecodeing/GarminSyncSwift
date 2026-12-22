protocol RequestHealthKitAuthorizationUseCaseProtocol: Sendable {
    func execute() async throws
}

struct RequestHealthKitAuthorizationUseCase: RequestHealthKitAuthorizationUseCaseProtocol {
    private let repository: HealthKitRepository

    init(repository: HealthKitRepository) {
        self.repository = repository
    }

    func execute() async throws {
        try await repository.requestAuthorization()
    }
}
