import Combine
import Foundation

@MainActor
final class DashboardViewModel: ObservableObject {
    @Published var connectionState: GarminConnectionState = .disconnected
    @Published var connectedDevice: GarminDevice?
    @Published var pipelineProgress = PipelineProgress(
        stage: .idle,
        stageFraction: 0,
        overallFraction: 0
    )
    @Published var discoveredFiles: [GarminSyncFile] = []
    @Published var batteryLevel: Int?
    @Published var lastSyncDate: Date?
    @Published var errorMessage: String?
    @Published var isLiveMetricsActive = false

    private let stateUseCase: DashboardStateUseCaseProtocol
    private let disconnectUseCase: DisconnectGarminDeviceUseCaseProtocol
    private let syncPipeline: SyncPipelineProtocol
    private let liveSessionUseCase: LiveSessionUseCaseProtocol
    private var cancellables: Set<AnyCancellable> = []

    init(
        stateUseCase: DashboardStateUseCaseProtocol,
        disconnectUseCase: DisconnectGarminDeviceUseCaseProtocol,
        syncPipeline: SyncPipelineProtocol,
        liveSessionUseCase: LiveSessionUseCaseProtocol
    ) {
        self.stateUseCase = stateUseCase
        self.disconnectUseCase = disconnectUseCase
        self.syncPipeline = syncPipeline
        self.liveSessionUseCase = liveSessionUseCase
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
        state.discoveredFiles.sink { [weak self] value in
            self?.discoveredFiles = value
        }.store(in: &cancellables)
        state.batteryLevel.sink { [weak self] value in
            self?.batteryLevel = value
        }.store(in: &cancellables)
        state.lastSyncDate.sink { [weak self] value in
            self?.lastSyncDate = value
        }.store(in: &cancellables)
        syncPipeline.progress.sink { [weak self] value in
            self?.pipelineProgress = value
            if case .failed(let error) = value.stage {
                self?.errorMessage = error.localizedMessage
            }
        }.store(in: &cancellables)
        liveSessionUseCase.isActive.sink { [weak self] value in
            self?.isLiveMetricsActive = value
        }.store(in: &cancellables)
    }

    func disconnect() {
        disconnectUseCase.execute()
    }

    func startLiveMetrics() {
        liveSessionUseCase.start()
    }

    func stopLiveMetrics() {
        liveSessionUseCase.stop()
    }

    var isSyncBusy: Bool {
        switch pipelineProgress.stage {
        case .idle, .completed, .failed:
            return false
        default:
            return true
        }
    }

    func sync() {
        syncPipeline.execute()
    }

    func dismissError() {
        errorMessage = nil
    }
}
