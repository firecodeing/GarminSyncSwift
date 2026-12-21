import Testing
@testable import GarminSyncIos

@MainActor
struct DisconnectGarminDeviceTests {
    @Test
    func executeForwardsToRepository() {
        let repository = GarminDeviceRepositoryMock()
        let sut = DisconnectGarminDeviceUseCase(repository: repository)

        sut.execute()

        #expect(repository.disconnectVoidCallsCount == 1)
    }
}
