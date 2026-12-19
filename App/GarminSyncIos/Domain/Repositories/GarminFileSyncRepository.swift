import Combine

@MainActor
protocol GarminFileSyncRepository: AnyObject {
    var syncState: AnyPublisher<GarminSyncState, Never> { get }
    var discoveredFiles: AnyPublisher<[GarminSyncFile], Never> { get }
    var downloadProgress: AnyPublisher<DownloadProgress?, Never> { get }

    func requestFileList()
}
