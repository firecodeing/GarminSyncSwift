import Testing
@testable import Domain

struct RequestGarminFileListTests {
    @Test
    func executeForwardsToRepository() async {
        let repository = GarminFileSyncRepositoryMock()
        let sut = RequestGarminFileListUseCase(repository: repository)

        await sut.execute()

        #expect(repository.requestFileListVoidCallsCount == 1)
    }
}
