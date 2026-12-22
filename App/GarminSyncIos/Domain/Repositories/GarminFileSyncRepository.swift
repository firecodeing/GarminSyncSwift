import Combine
import Foundation

// sourcery: AutoMockable
@MainActor
protocol GarminFileSyncRepository: AnyObject {
    var syncState: AnyPublisher<GarminSyncState, Never> { get }
    var discoveredFiles: AnyPublisher<[GarminSyncFile], Never> { get }
    var downloadProgress: AnyPublisher<DownloadProgress?, Never> { get }
    var fileProcessingEvents: AnyPublisher<FileProcessingEvent, Never> { get }
    var batteryLevel: AnyPublisher<Int?, Never> { get }
    var lastSyncDate: AnyPublisher<Date?, Never> { get }

    func requestFileList()
    func requestStopSync()
    func resetSyncedFlags()
}
