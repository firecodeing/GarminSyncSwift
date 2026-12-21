import Testing
@testable import GarminSyncIos

@MainActor
struct ReconnectLastDeviceTests {
    @Test
    func executeForwardsToRepository() {
        let repository = GarminDeviceRepositoryMock()
        let sut = ReconnectLastDeviceUseCase(repository: repository)

        sut.execute()

        #expect(repository.reconnectToLastDeviceVoidCallsCount == 1)
    }
}
