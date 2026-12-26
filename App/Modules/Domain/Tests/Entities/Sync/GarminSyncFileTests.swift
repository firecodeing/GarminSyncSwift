import Testing
@testable import Domain

struct GarminSyncFileTests {
    @Test
    func initStoresType() {
        let file = GarminSyncFile(type: .monitor)

        #expect(file.type == .monitor)
    }

    @Test
    func equalityAndHashing() {
        let first = GarminSyncFile(type: .activity)
        let same = GarminSyncFile(type: .activity)
        let different = GarminSyncFile(type: .deviceXml)

        #expect(first == same)
        #expect(first != different)
        #expect(Set([first, same, different]).count == 2)
    }
}
