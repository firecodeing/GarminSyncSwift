import Combine
@testable import GarminSyncIos

@MainActor
final class StubGarminFileSyncRepository: GarminFileSyncRepository {
    var requestFileListCallCount = 0

    let syncStateSubject = PassthroughSubject<GarminSyncState, Never>()
    let discoveredFilesSubject = PassthroughSubject<[GarminSyncFile], Never>()

    var syncState: AnyPublisher<GarminSyncState, Never> {
        syncStateSubject.eraseToAnyPublisher()
    }

    var discoveredFiles: AnyPublisher<[GarminSyncFile], Never> {
        discoveredFilesSubject.eraseToAnyPublisher()
    }

    func requestFileList() {
        requestFileListCallCount += 1
    }
}
