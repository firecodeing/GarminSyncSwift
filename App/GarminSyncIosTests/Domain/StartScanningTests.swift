import Testing
@testable import GarminSyncIos

@MainActor
struct StartScanningTests {
    @Test
    func executeForwardsToRepository() {
        let repository = GarminDeviceRepositoryMock()
        let sut = StartScanningUseCase(repository: repository)

        sut.execute()

        #expect(repository.startScanningVoidCallsCount == 1)
    }
}
