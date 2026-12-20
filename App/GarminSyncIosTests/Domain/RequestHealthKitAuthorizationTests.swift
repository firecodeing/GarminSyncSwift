import Testing
@testable import GarminSyncIos

@MainActor
struct RequestHealthKitAuthorizationTests {
    @Test
    func executeForwardsToRepository() async throws {
        let repository = StubHealthKitRepository()
        let sut = RequestHealthKitAuthorizationUseCase(repository: repository)

        try await sut.execute()

        #expect(repository.requestAuthorizationCallCount == 1)
    }

    @Test
    func executePropagatesError() async {
        let repository = StubHealthKitRepository()
        repository.shouldThrowError = true
        let sut = RequestHealthKitAuthorizationUseCase(repository: repository)

        await #expect(throws: StubError.testError) {
            try await sut.execute()
        }
        #expect(repository.requestAuthorizationCallCount == 1)
    }
}
