import Testing
@testable import GarminSyncIos

private enum TestError: Error {
    case testError
}

@MainActor
struct RequestHealthKitAuthorizationTests {
    @Test
    func executeForwardsToRepository() async throws {
        let repository = HealthKitRepositoryMock()
        let sut = RequestHealthKitAuthorizationUseCase(repository: repository)

        try await sut.execute()

        #expect(repository.requestAuthorizationVoidCallsCount == 1)
    }

    @Test
    func executePropagatesError() async {
        let repository = HealthKitRepositoryMock()
        repository.requestAuthorizationVoidThrowableError = TestError.testError
        let sut = RequestHealthKitAuthorizationUseCase(repository: repository)

        await #expect(throws: TestError.testError) {
            try await sut.execute()
        }
        #expect(repository.requestAuthorizationVoidCallsCount == 1)
    }
}
