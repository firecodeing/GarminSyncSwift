import Foundation
import Testing
@testable import GarminSyncIos

struct ConnectGarminDeviceTests {
    @Test
    func executeForwardsToRepository() async {
        let repository = GarminDeviceRepositoryMock()
        let sut = ConnectGarminDeviceUseCase(repository: repository)
        let device = GarminDevice(id: UUID(), name: "Test Device", rssi: -50)

        await sut.execute(to: device)

        #expect(repository.connectToDeviceGarminDeviceVoidCallsCount == 1)
        #expect(repository.connectToDeviceGarminDeviceVoidReceivedDevice == device)
    }
}
