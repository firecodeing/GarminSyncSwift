import Domain
import Foundation

/// Pipeline step state of the sync settings stepper.
enum StepState: Equatable {
    case pending
    case active
    case completed
}

@MainActor
public final class SyncSettingsScreenViewModel: ObservableObject {
    @Published var connectionState: GarminConnectionState = .disconnected
    @Published var pipelineProgress = PipelineProgress(
        stage: .idle,
        stageFraction: 0,
        overallFraction: 0
    )
    @Published var discoveredFiles: [GarminSyncFile] = []
    @Published var lastSyncDate: Date?
    /// The "Mark All as Not Synced" reset's progress: in flight with the
    /// watch-confirmed count against the listed total, or resting.
    @Published var resetProgress = SyncedFlagsResetProgress.idle

    private let stateUseCase: DashboardStateUseCaseProtocol
    private let syncPipeline: SyncPipelineUseCaseProtocol
    private let resetSyncedFlagsUseCase: ResetSyncedFlagsUseCaseProtocol
    /// Structured subscriptions to the state streams; cancelled with the
    /// view model. Each loop body writes `@Published` state, so the tasks
    /// keep the inherited Main-actor entry.
    private var stateTasks: [Task<Void, Never>] = []

    public init(
        stateUseCase: DashboardStateUseCaseProtocol,
        syncPipeline: SyncPipelineUseCaseProtocol,
        resetSyncedFlagsUseCase: ResetSyncedFlagsUseCaseProtocol
    ) {
        self.stateUseCase = stateUseCase
        self.syncPipeline = syncPipeline
        self.resetSyncedFlagsUseCase = resetSyncedFlagsUseCase
        let state = stateUseCase.execute()
        stateTasks.append(Task { [weak self] in
            for await value in state.connectionState {
                self?.connectionState = value
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in state.discoveredFiles {
                self?.discoveredFiles = value
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in state.lastSyncDate {
                self?.lastSyncDate = value
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in syncPipeline.progress {
                self?.pipelineProgress = value
            }
        })
        stateTasks.append(Task { [weak self] in
            for await value in resetSyncedFlagsUseCase.progress {
                self?.resetProgress = value
            }
        })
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
    /// device, no active sync, and no active reset.
    var syncDisabled: Bool {
        connectionState != .connected || isSyncBusy || resetProgress.inFlight
    }

    /// The reset progress label: "Marking N of X files…" once the reset's
    /// file list arrived, "Marking files…" before that; nil while no reset
    /// is in flight.
    var resetProgressText: String? {
        guard resetProgress.inFlight else { return nil }
        guard resetProgress.total > 0 else {
            return String(localized: "Marking files…")
        }
        return String(
            format: NSLocalizedString("Marking %d of %d files…", comment: "Reset progress"),
            resetProgress.marked,
            resetProgress.total
        )
    }

    func sync() {
        let pipeline = syncPipeline
        Task { @concurrent in
            await pipeline.execute()
        }
    }

    func stopSync() {
        let pipeline = syncPipeline
        Task { @concurrent in
            await pipeline.stopSync()
        }
    }

    func resetSyncedFlags() {
        let useCase = resetSyncedFlagsUseCase
        Task { @concurrent in
            await useCase.execute()
        }
    }

    // MARK: - Pipeline stepper

    func stepState(for index: Int) -> StepState {
        let currentStage = currentStepIndex
        if index < currentStage {
            return .completed
        } else if index == currentStage {
            return .active
        } else {
            return .pending
        }
    }

    var currentStepIndex: Int {
        switch pipelineProgress.stage {
        case .idle:
            return -1
        case .connecting:
            return 0
        case .requestingFiles, .downloadingFiles:
            return 1
        case .processingLocally:
            return 2
        case .exportingToHealthKit:
            return 3
        case .completed:
            return 4
        case .failed:
            return -1
        }
    }

    var pipelineStatusText: String {
        switch pipelineProgress.stage {
        case .idle:
            return String(localized: "Idle")
        case .connecting:
            return String(localized: "Connecting…")
        case .requestingFiles:
            return String(localized: "Requesting file list…")
        case .downloadingFiles(let total, let current, let completed):
            if let current {
                return String(
                    format: NSLocalizedString("Downloading %@ (%d of %d)…", comment: ""),
                    current.localizedDisplayName,
                    completed + 1,
                    total
                )
            }
            return String(
                format: NSLocalizedString("Downloading files (%d total)…", comment: ""),
                total
            )
        case .processingLocally(let current, _):
            return String(
                format: NSLocalizedString("Processing %@ locally…", comment: ""),
                current.localizedDisplayName
            )
        case .exportingToHealthKit(let current, _):
            return String(
                format: NSLocalizedString("Exporting %@ to HealthKit…", comment: ""),
                current.localizedDisplayName
            )
        case .completed:
            return String(localized: "Sync completed")
        case .failed(let error):
            return String(
                format: NSLocalizedString("Failed: %@", comment: ""),
                error.localizedMessage
            )
        }
    }

    var lastSyncText: String {
        guard let date = lastSyncDate else { return String(localized: "Never") }
        return DateFormatters.lastSync(date)
    }
}
