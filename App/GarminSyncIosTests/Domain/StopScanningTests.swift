import Testing
@testable import GarminSyncIos

@MainActor
struct StopScanningTests {
    @Test
    func executeForwardsToRepository() {
        let repository = StubGarminDeviceRepository()
        let sut = StopScanningUseCase(repository: repository)

        sut.execute()

        #expect(repository.stopScanningCallCount == 1)
    }
}
