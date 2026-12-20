import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct ConnectGarminDeviceTests {
    @Test
    func executeForwardsToRepository() {
        let repository = StubGarminDeviceRepository()
        let sut = ConnectGarminDeviceUseCase(repository: repository)
        let device = GarminDevice(id: UUID(), name: "vívoactive 5", rssi: -50)

        sut.execute(to: device)

        #expect(repository.connectCallCount == 1)
        #expect(repository.connectedTo == device)
    }
}
