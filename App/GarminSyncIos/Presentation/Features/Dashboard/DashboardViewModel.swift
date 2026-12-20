import Combine
import Foundation

@MainActor
final class DashboardViewModel: ObservableObject {
    @Published var connectionState: GarminConnectionState = .disconnected
    @Published var connectedDevice: GarminDevice?
    @Published var syncState: GarminSyncState = .idle
    @Published var discoveredFiles: [GarminSyncFile] = []
    @Published var downloadProgress: DownloadProgress?
    @Published var batteryLevel: Int?
    @Published var lastSyncDate: Date?
    @Published var errorMessage: String?

    private let stateUseCase: DashboardStateUseCaseProtocol
    private let disconnectUseCase: DisconnectGarminDeviceUseCase
    private let requestFileListUseCase: RequestGarminFileListUseCase
    private var cancellables: Set<AnyCancellable> = []

    init(
        stateUseCase: DashboardStateUseCaseProtocol,
        disconnectUseCase: DisconnectGarminDeviceUseCase,
        requestFileListUseCase: RequestGarminFileListUseCase
    ) {
        self.stateUseCase = stateUseCase
        self.disconnectUseCase = disconnectUseCase
        self.requestFileListUseCase = requestFileListUseCase
        let state = stateUseCase.execute()
        state.connectionState.sink { [weak self] value in
            self?.connectionState = value
        }.store(in: &cancellables)
        state.connectedDevice.sink { [weak self] value in
            self?.connectedDevice = value
        }.store(in: &cancellables)
        state.error.sink { [weak self] value in
            self?.errorMessage = value.map { $0.localizedMessage }
        }.store(in: &cancellables)
        state.syncState.sink { [weak self] value in
            self?.syncState = value
        }.store(in: &cancellables)
        state.discoveredFiles.sink { [weak self] value in
            self?.discoveredFiles = value
        }.store(in: &cancellables)
        state.downloadProgress.sink { [weak self] value in
            self?.downloadProgress = value
        }.store(in: &cancellables)
        state.batteryLevel.sink { [weak self] value in
            self?.batteryLevel = value
        }.store(in: &cancellables)
        state.lastSyncDate.sink { [weak self] value in
            self?.lastSyncDate = value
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
}
