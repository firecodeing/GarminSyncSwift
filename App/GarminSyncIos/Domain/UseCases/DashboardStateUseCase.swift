import Combine

@MainActor
protocol DashboardStateUseCase {
    var connectionState: AnyPublisher<GarminConnectionState, Never> { get }
    var connectedDevice: AnyPublisher<GarminDevice?, Never> { get }
    var errorMessage: AnyPublisher<String?, Never> { get }
    var syncState: AnyPublisher<GarminSyncState, Never> { get }
    var discoveredFiles: AnyPublisher<[GarminSyncFile], Never> { get }
    var downloadProgress: AnyPublisher<DownloadProgress?, Never> { get }
}

@MainActor
struct DashboardStateUseCaseImpl: DashboardStateUseCase {
    private let deviceRepository: GarminDeviceRepository
    private let fileSyncRepository: GarminFileSyncRepository

    init(deviceRepository: GarminDeviceRepository, fileSyncRepository: GarminFileSyncRepository) {
        self.deviceRepository = deviceRepository
        self.fileSyncRepository = fileSyncRepository
    }

    var connectionState: AnyPublisher<GarminConnectionState, Never> {
        deviceRepository.connectionState
    }

    var connectedDevice: AnyPublisher<GarminDevice?, Never> {
        deviceRepository.connectedDevice
    }

    var errorMessage: AnyPublisher<String?, Never> {
        deviceRepository.errorMessage
    }

    var syncState: AnyPublisher<GarminSyncState, Never> {
        fileSyncRepository.syncState
    }

    var discoveredFiles: AnyPublisher<[GarminSyncFile], Never> {
        fileSyncRepository.discoveredFiles
    }

    var downloadProgress: AnyPublisher<DownloadProgress?, Never> {
        fileSyncRepository.downloadProgress
    }
}
