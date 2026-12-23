import Testing
@testable import GarminSyncIos

struct StopScanningTests {
    @Test
    func executeForwardsToRepository() async {
        let repository = GarminDeviceRepositoryMock()
        let sut = StopScanningUseCase(repository: repository)

        await sut.execute()

        #expect(repository.stopScanningVoidCallsCount == 1)
    }
}
