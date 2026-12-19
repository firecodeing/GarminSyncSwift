import Combine
@testable import GarminSyncIos

@MainActor
final class StubGarminFileSyncRepository: GarminFileSyncRepository {
    var requestFileListCallCount = 0

    let syncStateSubject = PassthroughSubject<GarminSyncState, Never>()
    let discoveredFilesSubject = PassthroughSubject<[GarminSyncFile], Never>()
    let downloadProgressSubject = PassthroughSubject<DownloadProgress?, Never>()

    var syncState: AnyPublisher<GarminSyncState, Never> {
        syncStateSubject.eraseToAnyPublisher()
    }

    var discoveredFiles: AnyPublisher<[GarminSyncFile], Never> {
        discoveredFilesSubject.eraseToAnyPublisher()
    }

    var downloadProgress: AnyPublisher<DownloadProgress?, Never> {
        downloadProgressSubject.eraseToAnyPublisher()
    }

    func requestFileList() {
        requestFileListCallCount += 1
    }
}
