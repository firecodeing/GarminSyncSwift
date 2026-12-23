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
    /// The Training Readiness Score for the data device, computed by the
    /// shared Insights pipeline. Nil while the baseline is incomplete or
    /// the components are missing — the dashboard shows "Collecting
    /// baseline" instead of a fabricated score.
    @Published var readiness: ReadinessScore?

    private let stateUseCase: DashboardStateUseCaseProtocol
    private let syncPipeline: SyncPipelineUseCaseProtocol
    private let healthStatsUseCase: DashboardHealthStatsUseCaseProtocol
    private let myDayStatsUseCase: MyDayStatsUseCaseProtocol
    private let insightsUseCase: HealthInsightsUseCaseProtocol
    private let logger = SyncLogger(category: "alert")
    /// Structured subscriptions to the state streams; cancelled with the
    /// view model. Each loop body writes `@Published` state, so the tasks
    /// keep the inherited Main-actor entry.
    private var stateTasks: [Task<Void, Never>] = []
    private var healthStatsTask: Task<Void, Never>?

    init(
        stateUseCase: DashboardStateUseCaseProtocol,
        syncPipeline: SyncPipelineUseCaseProtocol,
        healthStatsUseCase: DashboardHealthStatsUseCaseProtocol,
        myDayStatsUseCase: MyDayStatsUseCaseProtocol,
        insightsUseCase: HealthInsightsUseCaseProtocol
    ) {
        self.stateUseCase = stateUseCase
        self.syncPipeline = syncPipeline
        self.healthStatsUseCase = healthStatsUseCase
        self.myDayStatsUseCase = myDayStatsUseCase
        self.insightsUseCase = insightsUseCase
        let state = stateUseCase.execute()
        stateTasks.append(Task { [weak self] in
            for await value in state.connectionState {
                self?.connectionState = value
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in state.connectedDevice {
                self?.connectedDevice = value
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in state.bluetoothState {
                self?.bluetoothState = value
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in state.dataDeviceId {
                guard let self else { break }
                guard self.dataDeviceId != value else { continue }
                self.dataDeviceId = value
                self.loadHealthStats()
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in state.error {
                self?.errorMessage = value.map { $0.localizedMessage }
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in syncPipeline.progress {
                guard let self else { break }
                self.pipelineProgress = value
                if case .failed(let error) = value.stage {
                    self.errorMessage = error.localizedMessage
                    self.logger.log(level: .error, "alert: pipeline .failed: \(error)")
                }
                if case .completed = value.stage {
                    self.loadHealthStats()
                }
            }
        })
    }

    /// Reloads the synced health stats, the My Day snapshot and the
    /// readiness score for the data device, or clears them when no data
    /// device is known. The data device is the connected watch or the last
    /// known device, so persisted data stays visible while disconnected. The
    /// heavy aggregation runs in a `@concurrent` task and hops back via
    /// `MainActor.run` only for the UI-owned `@Published` mutation. The
    /// readiness score reuses the shared Insights pipeline (HealthInsights).
    func loadHealthStats() {
        healthStatsTask?.cancel()
        guard let deviceId = dataDeviceId else {
            lastHeartRate = nil
            dailyActivity = []
            myDayStats = MyDayStatsSnapshot()
            readiness = nil
            return
        }
        let healthStats = healthStatsUseCase
        let myDayStats = myDayStatsUseCase
        let insights = insightsUseCase
        healthStatsTask = Task { @concurrent in
            let snapshot = await healthStats.execute(deviceId: deviceId, now: Date())
            let myDaySnapshot = await myDayStats.execute(deviceId: deviceId, now: Date())
            let insightsSnapshot = await insights.execute(deviceId: deviceId, now: Date())
            await MainActor.run { [weak self] in
                guard let self, !Task.isCancelled else { return }
                self.lastHeartRate = snapshot.lastHeartRate
                self.dailyActivity = snapshot.dailyActivity
                self.myDayStats = myDaySnapshot
                self.readiness = insightsSnapshot.readiness
            }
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
        let pipeline = syncPipeline
        Task { @concurrent in
            await pipeline.execute()
        }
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
