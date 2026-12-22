import Combine
import Foundation
import GarminCore
import OSLog

@MainActor
final class DeviceViewModel: ObservableObject {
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
    @Published var lastHeartRate: HeartRatePoint?
    @Published var heartRateHistory: [HeartRatePoint] = []
    @Published var dailyActivity: [DailyActivityTotal] = []
    @Published var myDayStats = MyDayStatsSnapshot()

    private let stateUseCase: DashboardStateUseCaseProtocol
    private let disconnectUseCase: DisconnectGarminDeviceUseCaseProtocol
    private let syncPipeline: SyncPipelineUseCaseProtocol
    private let resetSyncedFlagsUseCase: ResetSyncedFlagsUseCaseProtocol
    private let liveSessionUseCase: LiveSessionUseCaseProtocol
    private let healthStatsUseCase: DashboardHealthStatsUseCaseProtocol
    private let myDayStatsUseCase: MyDayStatsUseCaseProtocol
    private let graphSeriesUseCase: any GraphSeriesUseCaseProtocol
    private let logger = SyncLogger(category: "alert")
    private var cancellables: Set<AnyCancellable> = []
    private var healthStatsTask: Task<Void, Never>?

    init(
        stateUseCase: DashboardStateUseCaseProtocol,
        disconnectUseCase: DisconnectGarminDeviceUseCaseProtocol,
        syncPipeline: SyncPipelineUseCaseProtocol,
        resetSyncedFlagsUseCase: ResetSyncedFlagsUseCaseProtocol,
        liveSessionUseCase: LiveSessionUseCaseProtocol,
        healthStatsUseCase: DashboardHealthStatsUseCaseProtocol,
        myDayStatsUseCase: MyDayStatsUseCaseProtocol,
        graphSeriesUseCase: any GraphSeriesUseCaseProtocol
    ) {
        self.stateUseCase = stateUseCase
        self.disconnectUseCase = disconnectUseCase
        self.syncPipeline = syncPipeline
        self.resetSyncedFlagsUseCase = resetSyncedFlagsUseCase
        self.liveSessionUseCase = liveSessionUseCase
        self.healthStatsUseCase = healthStatsUseCase
        self.myDayStatsUseCase = myDayStatsUseCase
        self.graphSeriesUseCase = graphSeriesUseCase
        let state = stateUseCase.execute()
        state.connectionState.sink { [weak self] value in
            self?.connectionState = value
        }.store(in: &cancellables)
        state.connectedDevice.sink { [weak self] value in
            self?.connectedDevice = value
            self?.loadHealthStats()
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
                self?.logger.log(level: .error, "alert: pipeline .failed: \(error)")
            }
            if case .completed = value.stage {
                self?.loadHealthStats()
            }
        }.store(in: &cancellables)
        liveSessionUseCase.isActive.sink { [weak self] value in
            self?.isLiveMetricsActive = value
        }.store(in: &cancellables)
    }

    /// Reloads the synced health stats and the My Day snapshot for the
    /// connected device, or clears them when no device is connected.
    func loadHealthStats() {
        healthStatsTask?.cancel()
        guard let device = connectedDevice else {
            lastHeartRate = nil
            heartRateHistory = []
            dailyActivity = []
            myDayStats = MyDayStatsSnapshot()
            return
        }
        let deviceId = device.id.uuidString
        healthStatsTask = Task { [weak self] in
            guard let self else { return }
            let snapshot = await healthStatsUseCase.execute(deviceId: deviceId, now: Date())
            let myDaySnapshot = await myDayStatsUseCase.execute(deviceId: deviceId, now: Date())
            guard !Task.isCancelled else { return }
            lastHeartRate = snapshot.lastHeartRate
            heartRateHistory = snapshot.heartRateHistory
            dailyActivity = snapshot.dailyActivity
            myDayStats = myDaySnapshot
        }
    }

    /// Loads the bucketed graph series for one metric and range through the
    /// GraphSeries use case, or nil when no device is connected. The `now`
    /// parameter anchors the range window (the stress detail passes the end
    /// of the navigated day).
    func loadGraphSeries(
        metric: GraphSeriesSnapshot.Metric,
        range: GraphRange,
        now: Date = Date()
    ) async -> GraphSeriesSnapshot? {
        guard let device = connectedDevice else { return nil }
        return await graphSeriesUseCase.execute(
            deviceId: device.id.uuidString,
            metric: metric,
            range: range,
            now: now
        )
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

    /// The Stop button is enabled exactly while a sync is busy.
    var stopDisabled: Bool {
        !isSyncBusy
    }

    /// The Sync and "Mark All as Not Synced" buttons require a connected
    /// device and no active sync.
    var syncDisabled: Bool {
        connectionState != .connected || isSyncBusy
    }

    func sync() {
        syncPipeline.execute()
    }

    func stopSync() {
        syncPipeline.stopSync()
    }

    func resetSyncedFlags() {
        resetSyncedFlagsUseCase.execute()
    }

    func dismissError() {
        logger.log(level: .default, "dismissError: clearing errorMessage")
        errorMessage = nil
    }
}
