import Testing
@testable import GarminSyncIos

@MainActor
struct StopScanningTests {
    @Test
    func executeForwardsToRepository() {
        let repository = GarminDeviceRepositoryMock()
        let sut = StopScanningUseCase(repository: repository)

        sut.execute()

        #expect(repository.stopScanningVoidCallsCount == 1)
    }
}
