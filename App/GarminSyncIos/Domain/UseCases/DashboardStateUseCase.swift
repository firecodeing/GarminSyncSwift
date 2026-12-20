import Combine
import Foundation

struct DashboardStateSnapshot {
    let connectionState: AnyPublisher<GarminConnectionState, Never>
    let connectedDevice: AnyPublisher<GarminDevice?, Never>
    let error: AnyPublisher<GarminSyncError?, Never>
    let syncState: AnyPublisher<GarminSyncState, Never>
    let discoveredFiles: AnyPublisher<[GarminSyncFile], Never>
    let downloadProgress: AnyPublisher<DownloadProgress?, Never>
    let batteryLevel: AnyPublisher<Int?, Never>
    let lastSyncDate: AnyPublisher<Date?, Never>
}

// sourcery: AutoMockable
@MainActor
protocol DashboardStateUseCaseProtocol {
    func execute() -> DashboardStateSnapshot
}

// sourcery: AutoMockable
@MainActor
struct DashboardStateUseCase: DashboardStateUseCaseProtocol {
    private let deviceRepository: GarminDeviceRepository
    private let fileSyncRepository: GarminFileSyncRepository

    init(deviceRepository: GarminDeviceRepository, fileSyncRepository: GarminFileSyncRepository) {
        self.deviceRepository = deviceRepository
        self.fileSyncRepository = fileSyncRepository
    }

    func execute() -> DashboardStateSnapshot {
        DashboardStateSnapshot(
            connectionState: deviceRepository.connectionState,
            connectedDevice: deviceRepository.connectedDevice,
            error: deviceRepository.error,
            syncState: fileSyncRepository.syncState,
            discoveredFiles: fileSyncRepository.discoveredFiles,
            downloadProgress: fileSyncRepository.downloadProgress,
            batteryLevel: fileSyncRepository.batteryLevel,
            lastSyncDate: fileSyncRepository.lastSyncDate
        )
    }
}
