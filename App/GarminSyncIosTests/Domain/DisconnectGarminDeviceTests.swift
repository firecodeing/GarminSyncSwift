import Testing
@testable import GarminSyncIos

@MainActor
struct DisconnectGarminDeviceTests {
    @Test
    func executeForwardsToRepository() {
        let repository = StubGarminDeviceRepository()
        let sut = DisconnectGarminDeviceUseCase(repository: repository)

        sut.execute()

        #expect(repository.disconnectCallCount == 1)
    }
}
