import Testing
@testable import GarminSyncIos

@MainActor
struct StartScanningTests {
    @Test
    func executeForwardsToRepository() {
        let repository = StubGarminDeviceRepository()
        let sut = StartScanning(repository: repository)

        sut.execute()

        #expect(repository.startScanningCallCount == 1)
    }
}
