import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct BLEGarminRepositoryFileSyncTests {
    @Test
    func requestFileListQueuesUntilGFDIReady() {
        let repository = BLEGarminRepository(createCentral: false)
        var states: [GarminSyncState] = []
        let cancellable = repository.syncState.sink { states.append($0) }

        repository.requestFileList()

        #expect(states.last == .idle)
        withExtendedLifetime(cancellable) {}
    }

    @Test
    func requestFileListWhenReadySetsRequestingState() {
        let repository = BLEGarminRepositoryTestHelpers.makeRepositoryWithCommunicator()
        var states: [GarminSyncState] = []
        let cancellable = repository.syncState.sink { states.append($0) }

        repository.requestFileList()

        #expect(states.last == .requestingFileList)
        withExtendedLifetime(cancellable) {}
    }
}
