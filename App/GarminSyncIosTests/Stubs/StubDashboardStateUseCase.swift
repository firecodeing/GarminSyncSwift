import Combine
import Foundation
@testable import GarminSyncIos

@MainActor
final class StubDashboardStateUseCase: DashboardStateUseCaseProtocol {
    let connectionStateSubject = PassthroughSubject<GarminConnectionState, Never>()
    let connectedDeviceSubject = PassthroughSubject<GarminDevice?, Never>()
    let errorSubject = PassthroughSubject<GarminSyncError?, Never>()
    let syncStateSubject = PassthroughSubject<GarminSyncState, Never>()
    let discoveredFilesSubject = PassthroughSubject<[GarminSyncFile], Never>()
    let downloadProgressSubject = PassthroughSubject<DownloadProgress?, Never>()
    let batteryLevelSubject = PassthroughSubject<Int?, Never>()
    let lastSyncDateSubject = PassthroughSubject<Date?, Never>()

    func execute() -> DashboardStateSnapshot {
        DashboardStateSnapshot(
            connectionState: connectionStateSubject.eraseToAnyPublisher(),
            connectedDevice: connectedDeviceSubject.eraseToAnyPublisher(),
            error: errorSubject.eraseToAnyPublisher(),
            syncState: syncStateSubject.eraseToAnyPublisher(),
            discoveredFiles: discoveredFilesSubject.eraseToAnyPublisher(),
            downloadProgress: downloadProgressSubject.eraseToAnyPublisher(),
            batteryLevel: batteryLevelSubject.eraseToAnyPublisher(),
            lastSyncDate: lastSyncDateSubject.eraseToAnyPublisher()
        )
    }
}
