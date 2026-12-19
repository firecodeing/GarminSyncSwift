import Foundation
import Testing
@testable import GarminSyncIos

struct GarminDeviceTests {
    @Test
    func initStoresProperties() {
        let id = UUID()

        let device = GarminDevice(id: id, name: "vívoactive 5", rssi: -42)

        #expect(device.id == id)
        #expect(device.name == "vívoactive 5")
        #expect(device.rssi == -42)
    }

    @Test
    func defaultValues() {
        let device = GarminDevice(id: UUID())

        #expect(device.name == nil)
        #expect(device.rssi == 0)
    }

    @Test
    func equalityAndHashing() {
        let id = UUID()
        let first = GarminDevice(id: id, name: "A", rssi: -1)
        let same = GarminDevice(id: id, name: "A", rssi: -1)
        let different = GarminDevice(id: UUID(), name: "A", rssi: -1)

        #expect(first == same)
        #expect(first != different)
        #expect(Set([first, same, different]).count == 2)
    }
}
