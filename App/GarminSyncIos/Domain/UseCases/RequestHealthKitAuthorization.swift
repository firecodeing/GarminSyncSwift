protocol RequestHealthKitAuthorizationUseCase {
    func execute() async throws
}

struct RequestHealthKitAuthorization: RequestHealthKitAuthorizationUseCase {
    private let repository: HealthKitRepository

    init(repository: HealthKitRepository) {
        self.repository = repository
    }

    func execute() async throws {
        try await repository.requestAuthorization()
    }
}
