import Testing
@testable import GarminSyncIos

struct GarminSyncFileTests {
    @Test
    func initStoresName() {
        let file = GarminSyncFile(name: "Monitoring")

        #expect(file.name == "Monitoring")
    }

    @Test
    func equalityAndHashing() {
        let first = GarminSyncFile(name: "Monitoring")
        let same = GarminSyncFile(name: "Monitoring")
        let different = GarminSyncFile(name: "DeviceXml")

        #expect(first == same)
        #expect(first != different)
        #expect(Set([first, same, different]).count == 2)
    }
}
