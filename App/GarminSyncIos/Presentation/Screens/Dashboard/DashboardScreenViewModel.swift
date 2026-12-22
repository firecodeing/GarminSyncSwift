import Combine
import Foundation
import GarminCore
import OSLog

@MainActor
final class DashboardScreenViewModel: ObservableObject {
    @Published var connectionState: GarminConnectionState = .disconnected
    @Published var connectedDevice: GarminDevice?
    @Published var bluetoothState: BluetoothState = .unknown
    /// The device whose persisted data the dashboard renders: the connected
    /// watch, or the last known device while disconnected.
    @Published var dataDeviceId: String?
    @Published var pipelineProgress = PipelineProgress(
        stage: .idle,
        stageFraction: 0,
        overallFraction: 0
    )
    @Published var errorMessage: String?
    @Published var lastHeartRate: HeartRatePoint?
    @Published var dailyActivity: [DailyActivityTotal] = []
    @Published var myDayStats = MyDayStatsSnapshot()

    private let stateUseCase: DashboardStateUseCaseProtocol
    private let syncPipeline: SyncPipelineUseCaseProtocol
    private let healthStatsUseCase: DashboardHealthStatsUseCaseProtocol
    private let myDayStatsUseCase: MyDayStatsUseCaseProtocol
    private let logger = SyncLogger(category: "alert")
    private var cancellables: Set<AnyCancellable> = []
    private var healthStatsTask: Task<Void, Never>?

    init(
        stateUseCase: DashboardStateUseCaseProtocol,
        syncPipeline: SyncPipelineUseCaseProtocol,
        healthStatsUseCase: DashboardHealthStatsUseCaseProtocol,
        myDayStatsUseCase: MyDayStatsUseCaseProtocol
    ) {
        self.stateUseCase = stateUseCase
        self.syncPipeline = syncPipeline
        self.healthStatsUseCase = healthStatsUseCase
        self.myDayStatsUseCase = myDayStatsUseCase
        let state = stateUseCase.execute()
        state.connectionState.sink { [weak self] value in
            self?.connectionState = value
        }.store(in: &cancellables)
        state.connectedDevice.sink { [weak self] value in
            self?.connectedDevice = value
        }.store(in: &cancellables)
        state.bluetoothState.sink { [weak self] value in
            self?.bluetoothState = value
        }.store(in: &cancellables)
        state.dataDeviceId.sink { [weak self] value in
            guard let self, self.dataDeviceId != value else { return }
            self.dataDeviceId = value
            self.loadHealthStats()
        }.store(in: &cancellables)
        state.error.sink { [weak self] value in
            self?.errorMessage = value.map { $0.localizedMessage }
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
    }

    /// Reloads the synced health stats and the My Day snapshot for the data
    /// device, or clears them when no data device is known. The data device
    /// is the connected watch or the last known device, so persisted data
    /// stays visible while disconnected.
    func loadHealthStats() {
        healthStatsTask?.cancel()
        guard let deviceId = dataDeviceId else {
            lastHeartRate = nil
            dailyActivity = []
            myDayStats = MyDayStatsSnapshot()
            return
        }
        healthStatsTask = Task { [weak self] in
            guard let self else { return }
            let snapshot = await healthStatsUseCase.execute(deviceId: deviceId, now: Date())
            let myDaySnapshot = await myDayStatsUseCase.execute(deviceId: deviceId, now: Date())
            guard !Task.isCancelled else { return }
            lastHeartRate = snapshot.lastHeartRate
            dailyActivity = snapshot.dailyActivity
            myDayStats = myDaySnapshot
        }
    }

    var isSyncBusy: Bool {
        switch pipelineProgress.stage {
        case .idle, .completed, .failed:
            return false
        default:
            return true
        }
    }

    /// The Sync button requires a connected device and no active sync.
    var syncDisabled: Bool {
        connectionState != .connected || isSyncBusy
    }

    func sync() {
        syncPipeline.execute()
    }

    func dismissError() {
        logger.log(level: .default, "dismissError: clearing errorMessage")
        errorMessage = nil
    }

    /// The most recent day that has any synced activity data.
    var latestActivityTotal: DailyActivityTotal? {
        dailyActivity.last { total in
            total.steps != nil || total.calories != nil || total.activeCalories != nil
                || total.distance != nil || total.ascent != nil
        }
    }

    /// "deep 1h12m · light 4h05m · rem 1h38m" for the sleep card.
    func stageSummary(for session: MyDayStatsSnapshot.SleepSession) -> String {
        [
            "deep \(DurationFormatters.compact(session.deepDuration))",
            "light \(DurationFormatters.compact(session.lightDuration))",
            "rem \(DurationFormatters.compact(session.remDuration))",
        ]
        .joined(separator: " · ")
    }
}
