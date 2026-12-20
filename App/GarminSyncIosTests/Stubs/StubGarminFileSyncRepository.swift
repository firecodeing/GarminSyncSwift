import Combine
import Foundation
@testable import GarminSyncIos

@MainActor
final class StubGarminFileSyncRepository: GarminFileSyncRepository {
    var requestFileListCallCount = 0

    let syncStateSubject = PassthroughSubject<GarminSyncState, Never>()
    let discoveredFilesSubject = PassthroughSubject<[GarminSyncFile], Never>()
    let downloadProgressSubject = PassthroughSubject<DownloadProgress?, Never>()
    let fileProcessingEventsSubject = PassthroughSubject<FileProcessingEvent, Never>()
    let batteryLevelSubject = PassthroughSubject<Int?, Never>()
    let lastSyncDateSubject = PassthroughSubject<Date?, Never>()

    var syncState: AnyPublisher<GarminSyncState, Never> {
        syncStateSubject.eraseToAnyPublisher()
    }

    var discoveredFiles: AnyPublisher<[GarminSyncFile], Never> {
        discoveredFilesSubject.eraseToAnyPublisher()
    }

    var downloadProgress: AnyPublisher<DownloadProgress?, Never> {
        downloadProgressSubject.eraseToAnyPublisher()
    }

    var fileProcessingEvents: AnyPublisher<FileProcessingEvent, Never> {
        fileProcessingEventsSubject.eraseToAnyPublisher()
    }

    var batteryLevel: AnyPublisher<Int?, Never> {
        batteryLevelSubject.eraseToAnyPublisher()
    }

    var lastSyncDate: AnyPublisher<Date?, Never> {
        lastSyncDateSubject.eraseToAnyPublisher()
    }

    func requestFileList() {
        requestFileListCallCount += 1
    }
}
