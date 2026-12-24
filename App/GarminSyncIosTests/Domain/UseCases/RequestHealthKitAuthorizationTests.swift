import Testing
@testable import Domain

private enum TestError: Error {
    case testError
}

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
