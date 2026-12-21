import Testing
@testable import GarminSyncIos

@MainActor
struct RequestGarminFileListTests {
    @Test
    func executeForwardsToRepository() {
        let repository = GarminFileSyncRepositoryMock()
        let sut = RequestGarminFileListUseCase(repository: repository)

        sut.execute()

        #expect(repository.requestFileListVoidCallsCount == 1)
    }
}
