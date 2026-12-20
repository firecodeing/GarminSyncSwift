import Testing
@testable import GarminSyncIos

@MainActor
struct RequestGarminFileListTests {
    @Test
    func executeForwardsToRepository() {
        let repository = StubGarminFileSyncRepository()
        let sut = RequestGarminFileListUseCase(repository: repository)

        sut.execute()

        #expect(repository.requestFileListCallCount == 1)
    }
}
