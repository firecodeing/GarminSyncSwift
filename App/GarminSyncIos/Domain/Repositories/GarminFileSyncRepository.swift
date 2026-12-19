import Combine

@MainActor
protocol GarminFileSyncRepository: AnyObject {
    var syncState: AnyPublisher<GarminSyncState, Never> { get }
    var discoveredFiles: AnyPublisher<[GarminSyncFile], Never> { get }

    func requestFileList()
}
