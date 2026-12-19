import Combine
import Foundation

@MainActor
final class DashboardViewModel: ObservableObject {
    @Published var connectionState: GarminConnectionState = .disconnected
    @Published var connectedDevice: GarminDevice?
    @Published var syncState: GarminSyncState = .idle
    @Published var discoveredFiles: [GarminSyncFile] = []
    @Published var downloadProgress: DownloadProgress?
    @Published var errorMessage: String?

    private let disconnectUseCase: DisconnectGarminDeviceUseCase
    private let requestFileListUseCase: RequestGarminFileListUseCase
    private var cancellables: Set<AnyCancellable> = []

    init(
        deviceRepository: GarminDeviceRepository,
        fileSyncRepository: GarminFileSyncRepository,
        disconnectUseCase: DisconnectGarminDeviceUseCase,
        requestFileListUseCase: RequestGarminFileListUseCase
    ) {
        self.disconnectUseCase = disconnectUseCase
        self.requestFileListUseCase = requestFileListUseCase
        deviceRepository.connectionState.sink { [weak self] value in
            self?.connectionState = value
            if value == .connected {
                self?.requestFileListIfEnabled()
            }
        }.store(in: &cancellables)
        deviceRepository.connectedDevice.sink { [weak self] value in
            self?.connectedDevice = value
        }.store(in: &cancellables)
        deviceRepository.errorMessage.sink { [weak self] value in
            self?.errorMessage = value
        }.store(in: &cancellables)
        fileSyncRepository.syncState.sink { [weak self] value in
            self?.syncState = value
        }.store(in: &cancellables)
        fileSyncRepository.discoveredFiles.sink { [weak self] value in
            self?.discoveredFiles = value
        }.store(in: &cancellables)
        fileSyncRepository.downloadProgress.sink { [weak self] value in
            self?.downloadProgress = value
        }.store(in: &cancellables)
    }

    func disconnect() {
        disconnectUseCase.execute()
    }

    var isSyncBusy: Bool {
        if case .requestingFileList = syncState { return true }
        return downloadProgress != nil
    }

    func sync() {
        requestFileListUseCase.execute()
    }

    func dismissError() {
        errorMessage = nil
    }

    private func requestFileListIfEnabled() {
        guard syncOnConnect else { return }
        requestFileListUseCase.execute()
    }

    private var syncOnConnect: Bool {
        guard UserDefaults.standard.object(forKey: "syncOnConnect") != nil else { return true }
        return UserDefaults.standard.bool(forKey: "syncOnConnect")
    }
}
