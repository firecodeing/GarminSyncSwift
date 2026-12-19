import Combine
@testable import GarminSyncIos

@MainActor
final class StubDashboardStateUseCase: DashboardStateUseCase {
    let connectionStateSubject = PassthroughSubject<GarminConnectionState, Never>()
    let connectedDeviceSubject = PassthroughSubject<GarminDevice?, Never>()
    let errorMessageSubject = PassthroughSubject<String?, Never>()
    let syncStateSubject = PassthroughSubject<GarminSyncState, Never>()
    let discoveredFilesSubject = PassthroughSubject<[GarminSyncFile], Never>()
    let downloadProgressSubject = PassthroughSubject<DownloadProgress?, Never>()

    var connectionState: AnyPublisher<GarminConnectionState, Never> {
        connectionStateSubject.eraseToAnyPublisher()
    }

    var connectedDevice: AnyPublisher<GarminDevice?, Never> {
        connectedDeviceSubject.eraseToAnyPublisher()
    }

    var errorMessage: AnyPublisher<String?, Never> {
        errorMessageSubject.eraseToAnyPublisher()
    }

    var syncState: AnyPublisher<GarminSyncState, Never> {
        syncStateSubject.eraseToAnyPublisher()
    }

    var discoveredFiles: AnyPublisher<[GarminSyncFile], Never> {
        discoveredFilesSubject.eraseToAnyPublisher()
    }

    var downloadProgress: AnyPublisher<DownloadProgress?, Never> {
        downloadProgressSubject.eraseToAnyPublisher()
    }
}
