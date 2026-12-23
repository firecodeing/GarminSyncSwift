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
                // Only a reading from today counts for the dashboard; a
                // latest sample from a previous day renders as an em dash.
                let today = Calendar.current.startOfDay(for: Date())
                if let point = snapshot.lastHeartRate, point.timestamp >= today {
                    self.lastHeartRate = point
                } else {
                    self.lastHeartRate = nil
                }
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

    /// Today's activity total, or nil when today has no synced data —
    /// previous days are never shown as a fallback.
    var latestActivityTotal: DailyActivityTotal? {
        let calendar = Calendar.current
        return dailyActivity.last { total in
            calendar.isDate(total.date, inSameDayAs: Date())
                && (total.steps != nil || total.calories != nil || total.activeCalories != nil
                    || total.distance != nil || total.ascent != nil)
        }
    }

    // MARK: - Dashboard display values

    /// Time-of-day greeting for the header.
    var greeting: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<12:
            return String(localized: "Good morning")
        case 12..<17:
            return String(localized: "Good afternoon")
        default:
            return String(localized: "Good evening")
        }
    }

    /// Today's date as the header title.
    var todayTitle: String {
        DateFormatters.dayTitle(Date())
    }

    /// "Synced <date>" subtitle under the header title, or nil when no
    /// sync has been recorded yet.
    var syncSubtitle: String? {
        myDayStats.lastSyncDate.map { date in
            String(
                format: NSLocalizedString("Synced %@", comment: "Last-sync date subtitle"),
                DateFormatters.headerDate(date)
            )
        }
    }

    /// The connection warning shown while the watch is not connected:
    /// Bluetooth off (or unauthorized/unsupported) gets its own variant,
    /// every other state while disconnected is "watch not connected".
    /// Nil while connected, so no content renders.
    var connectionWarning: (systemImage: String, title: String, message: String)? {
        guard connectionState != .connected else { return nil }
        switch bluetoothState {
        case .poweredOff, .unauthorized, .unsupported:
            return (
                systemImage: "antenna.radiowaves.left.and.right",
                title: String(localized: "Bluetooth Is Off"),
                message: String(localized: "Turn on Bluetooth to reconnect your watch and sync new data.")
            )
        default:
            return (
                systemImage: "figure.run.circle",
                title: String(localized: "Watch Not Connected"),
                message: String(localized: "Open Settings to reconnect your watch or sync your data.")
            )
        }
    }

    /// Band label of the readiness pill, or nil while no readiness score
    /// is computable — the pill renders only alongside a score.
    var readinessBandLabel: String? {
        readiness.map { bandLabel(for: $0.band) }
    }

    /// Pill tint of the readiness band, or nil while no readiness score
    /// is computable — the pill renders only alongside a score.
    var readinessBandTint: StatusPill.Tint? {
        readiness.map { bandTint(for: $0.band) }
    }

    /// Readiness band mapping: the pill label of each band.
    private func bandLabel(for band: ReadinessBand) -> String {
        switch band {
        case .ready:
            return String(localized: "Ready")
        case .moderate:
            return String(localized: "Moderate")
        case .recover:
            return String(localized: "Recover")
        }
    }

    /// Readiness band mapping: the pill tint of each band.
    private func bandTint(for band: ReadinessBand) -> StatusPill.Tint {
        switch band {
        case .ready:
            return .green
        case .moderate:
            return .amber
        case .recover:
            return .red
        }
    }

    /// Missing metric data renders as an em dash, never a fabricated value.
    var stepsValue: String {
        guard let steps = latestActivityTotal?.steps else { return "—" }
        return NumberFormatters.integer(steps)
    }

    var activeCaloriesValue: String {
        guard let activeCalories = latestActivityTotal?.activeCalories else { return "—" }
        return NumberFormatters.decimal1(activeCalories)
    }

    var heartRateValue: String {
        guard let point = lastHeartRate else { return "—" }
        return String(
            format: NSLocalizedString("%d bpm", comment: "Heart rate in beats per minute"),
            point.heartRate
        )
    }

    var bodyBatteryValue: String {
        guard let level = myDayStats.bodyBattery.currentLevel else { return "—" }
        return "\(level)"
    }

    var bodyBatterySymbol: String? {
        myDayStats.bodyBattery.currentLevel.map {
            BatterySymbolMapper.batterySymbol(for: $0)
        }
    }

    var sleepRowValue: String {
        let score = myDayStats.sleep.session?.overallScore
            ?? myDayStats.sleep.assessment?.overallScore
        guard let score else { return "—" }
        return String(format: NSLocalizedString("Score %d", comment: "Sleep score"), score)
    }

    var stressRowValue: String {
        guard let score = myDayStats.stress.averageScore else { return "—" }
        return "\(score) · \(StressCategoryMapper.label(for: score))"
    }

    var hrvRowValue: String {
        guard
            let summary = myDayStats.hrv.summary,
            let lastNight = summary.lastNightAverage else { return "—" }
        return "\(Int(lastNight.rounded())) ms · \(HrvStatusMapper.shortStatus(lastNight: lastNight, summary: summary))"
    }
}
