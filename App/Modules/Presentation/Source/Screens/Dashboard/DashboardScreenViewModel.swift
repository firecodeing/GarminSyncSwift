import Domain
import Foundation

@MainActor
public final class DashboardScreenViewModel: ObservableObject {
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
    @Published var dailyActivity: [DailyActivityTotal] = []
    @Published var myDayStats = MyDayStatsSnapshot()
    /// The latest watch-reported HRV summary, loaded through the shared
    /// HrvNightSummary use case so the dashboard and the HRV detail screen
    /// show the same night average.
    @Published var hrvNightSummary: MyDayStatsSnapshot.HrvSummary?
    /// The Training Readiness Score for the data device, computed by the
    /// shared Insights pipeline. Nil while the baseline is incomplete or
    /// the components are missing — the dashboard shows "Collecting
    /// baseline" instead of a fabricated score.
    @Published var readiness: ReadinessScore?
    /// The latest live-metrics snapshot while a live session is active;
    /// nil when no session is active. The dashboard goal gauge prefers
    /// these realtime values over the synced file-derived totals.
    @Published var liveSnapshot: LiveMetricsSnapshot?

    private let stateUseCase: DashboardStateUseCaseProtocol
    private let syncPipeline: SyncPipelineUseCaseProtocol
    private let healthStatsUseCase: DashboardHealthStatsUseCaseProtocol
    private let myDayStatsUseCase: MyDayStatsUseCaseProtocol
    private let insightsUseCase: HealthInsightsUseCaseProtocol
    private let hrvNightSummaryUseCase: HrvNightSummaryUseCaseProtocol
    /// Structured subscriptions to the state streams; cancelled with the
    /// view model. Each loop body writes `@Published` state, so the tasks
    /// keep the inherited Main-actor entry.
    private var stateTasks: [Task<Void, Never>] = []
    private var healthStatsTask: Task<Void, Never>?

    public init(
        stateUseCase: DashboardStateUseCaseProtocol,
        syncPipeline: SyncPipelineUseCaseProtocol,
        healthStatsUseCase: DashboardHealthStatsUseCaseProtocol,
        myDayStatsUseCase: MyDayStatsUseCaseProtocol,
        insightsUseCase: HealthInsightsUseCaseProtocol,
        hrvNightSummaryUseCase: HrvNightSummaryUseCaseProtocol,
        liveMetricsUseCase: (any LiveMetricsUseCaseProtocol)? = nil
    ) {
        self.stateUseCase = stateUseCase
        self.syncPipeline = syncPipeline
        self.healthStatsUseCase = healthStatsUseCase
        self.myDayStatsUseCase = myDayStatsUseCase
        self.insightsUseCase = insightsUseCase
        self.hrvNightSummaryUseCase = hrvNightSummaryUseCase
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
                }
                if case .completed = value.stage {
                    self.loadHealthStats()
                }
            }
        })
        if let liveMetricsUseCase {
            // The shared live session (HeartRateDetailScreenViewModel
            // precedent): while a session is active the gauge shows the
            // watch's realtime values; the service publishes nil when it
            // ends, restoring the synced totals.
            let liveState = liveMetricsUseCase.execute()
            stateTasks.append(Task { [weak self] in
                for await snapshot in liveState.snapshot {
                    self?.liveSnapshot = snapshot
                }
            })
        }
    }

    /// The pure display content of the dashboard screen, derived from the
    /// published state — the header, badges, values and takeaways live
    /// in ``DashboardCardContent`` so the view model keeps only the
    /// state and the use-case wiring.
    var cardContent: DashboardCardContent {
        DashboardCardContent(
            myDayStats: myDayStats,
            hrvNightSummary: hrvNightSummary,
            readiness: readiness,
            dailyActivity: dailyActivity,
            pipelineProgress: pipelineProgress,
            connectionState: connectionState,
            bluetoothState: bluetoothState,
            liveSnapshot: liveSnapshot
        )
    }

    /// Reloads the synced health stats, the My Day snapshot and the
    /// readiness score for the data device, or clears them when no data
    /// device is known. The data device is the connected watch or the last
    /// known device, so persisted data stays visible while disconnected. The
    /// heavy aggregation runs in a `@concurrent` task and hops back via
    /// `MainActor.run` only for the UI-owned `@Published` mutation. The
    /// readiness score reuses the shared Insights pipeline (HealthInsights).
    public func loadHealthStats() {
        healthStatsTask?.cancel()
        guard let deviceId = dataDeviceId else {
            dailyActivity = []
            myDayStats = MyDayStatsSnapshot()
            hrvNightSummary = nil
            readiness = nil
            return
        }
        let healthStats = healthStatsUseCase
        let myDayStats = myDayStatsUseCase
        let insights = insightsUseCase
        let hrvNightSummary = hrvNightSummaryUseCase
        healthStatsTask = Task { @concurrent in
            let snapshot = await healthStats.execute(deviceId: deviceId, now: Date())
            let myDaySnapshot = await myDayStats.execute(deviceId: deviceId, now: Date())
            let insightsSnapshot = await insights.execute(deviceId: deviceId, now: Date())
            let latestHrvSummary = await hrvNightSummary.latest(deviceId: deviceId)
            await MainActor.run { [weak self] in
                guard let self, !Task.isCancelled else { return }
                self.dailyActivity = snapshot.dailyActivity
                self.myDayStats = myDaySnapshot
                self.hrvNightSummary = latestHrvSummary
                self.readiness = insightsSnapshot.readiness
            }
        }
    }

    func sync() {
        let pipeline = syncPipeline
        Task { @concurrent in
            await pipeline.execute()
        }
    }

    func dismissError() {
        errorMessage = nil
    }
}
