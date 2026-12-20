import Testing
@testable import GarminSyncIos

@MainActor
struct ReconnectLastDeviceTests {
    @Test
    func executeForwardsToRepository() {
        let repository = StubGarminDeviceRepository()
        let sut = ReconnectLastDevice(repository: repository)

        sut.execute()

        #expect(repository.reconnectToLastDeviceCallCount == 1)
    }
}
