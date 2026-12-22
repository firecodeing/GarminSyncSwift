import Testing
@testable import GarminSyncIos

struct StartScanningTests {
    @Test
    func executeForwardsToRepository() async {
        let repository = GarminDeviceRepositoryMock()
        let sut = StartScanningUseCase(repository: repository)

        await sut.execute()

        #expect(repository.startScanningVoidCallsCount == 1)
    }
}
