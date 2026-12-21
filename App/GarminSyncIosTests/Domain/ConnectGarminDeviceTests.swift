import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct ConnectGarminDeviceTests {
    @Test
    func executeForwardsToRepository() {
        let repository = GarminDeviceRepositoryMock()
        let sut = ConnectGarminDeviceUseCase(repository: repository)
        let device = GarminDevice(id: UUID(), name: "Test Device", rssi: -50)

        sut.execute(to: device)

        #expect(repository.connectToDeviceGarminDeviceVoidCallsCount == 1)
        #expect(repository.connectToDeviceGarminDeviceVoidReceivedDevice == device)
    }
}
