import Testing
@testable import GarminSyncIos

struct ReconnectLastDeviceTests {
    @Test
    func executeForwardsToRepository() async {
        let repository = GarminDeviceRepositoryMock()
        let sut = ReconnectLastDeviceUseCase(repository: repository)

        await sut.execute()

        #expect(repository.reconnectToLastDeviceVoidCallsCount == 1)
    }
}
