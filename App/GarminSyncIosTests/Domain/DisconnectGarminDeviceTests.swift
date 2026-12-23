import Testing
@testable import Domain

struct DisconnectGarminDeviceTests {
    @Test
    func executeForwardsToRepository() async {
        let repository = GarminDeviceRepositoryMock()
        let sut = DisconnectGarminDeviceUseCase(repository: repository)

        await sut.execute()

        #expect(repository.disconnectVoidCallsCount == 1)
    }
}
