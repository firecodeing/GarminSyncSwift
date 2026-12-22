import Combine
import Foundation

struct DashboardStateSnapshot {
    let connectionState: AnyPublisher<GarminConnectionState, Never>
    let connectedDevice: AnyPublisher<GarminDevice?, Never>
    let bluetoothState: AnyPublisher<BluetoothState, Never>
    /// The device whose persisted data the dashboard and insights render:
    /// the connected watch, or — while nothing is connected — the last
    /// known device retained in the registration store.
    let dataDeviceId: AnyPublisher<String?, Never>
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
    private let registrationRepository: DeviceRegistrationRepository

    init(
        deviceRepository: GarminDeviceRepository,
        fileSyncRepository: GarminFileSyncRepository,
        registrationRepository: DeviceRegistrationRepository
    ) {
        self.deviceRepository = deviceRepository
        self.fileSyncRepository = fileSyncRepository
        self.registrationRepository = registrationRepository
    }

    func execute() -> DashboardStateSnapshot {
        // The data device is the connected watch's id when one is
        // connected, otherwise the retained last known id, so offline
        // screens can query persistence for the last synced device.
        let dataDeviceId = deviceRepository.connectedDevice
            .map { $0?.id.uuidString }
            .combineLatest(registrationRepository.lastConnectedDeviceIdPublisher) { connectedId, lastId in
                connectedId ?? lastId?.uuidString
            }
            .eraseToAnyPublisher()
        return DashboardStateSnapshot(
            connectionState: deviceRepository.connectionState,
            connectedDevice: deviceRepository.connectedDevice,
            bluetoothState: deviceRepository.bluetoothState,
            dataDeviceId: dataDeviceId,
            error: deviceRepository.error,
            syncState: fileSyncRepository.syncState,
            discoveredFiles: fileSyncRepository.discoveredFiles,
            downloadProgress: fileSyncRepository.downloadProgress,
            batteryLevel: fileSyncRepository.batteryLevel,
            lastSyncDate: fileSyncRepository.lastSyncDate
        )
    }
}
