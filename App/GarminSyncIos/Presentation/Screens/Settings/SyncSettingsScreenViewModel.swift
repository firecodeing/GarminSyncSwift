import Combine
import Foundation

/// Pipeline step state of the sync settings stepper.
enum StepState: Equatable {
    case pending
    case active
    case completed
}

@MainActor
final class SyncSettingsScreenViewModel: ObservableObject {
    @Published var connectionState: GarminConnectionState = .disconnected
    @Published var pipelineProgress = PipelineProgress(
        stage: .idle,
        stageFraction: 0,
        overallFraction: 0
    )
    @Published var discoveredFiles: [GarminSyncFile] = []
    @Published var lastSyncDate: Date?

    private let stateUseCase: DashboardStateUseCaseProtocol
    private let syncPipeline: SyncPipelineUseCaseProtocol
    private let resetSyncedFlagsUseCase: ResetSyncedFlagsUseCaseProtocol
    private var cancellables: Set<AnyCancellable> = []

    init(
        stateUseCase: DashboardStateUseCaseProtocol,
        syncPipeline: SyncPipelineUseCaseProtocol,
        resetSyncedFlagsUseCase: ResetSyncedFlagsUseCaseProtocol
    ) {
        self.stateUseCase = stateUseCase
        self.syncPipeline = syncPipeline
        self.resetSyncedFlagsUseCase = resetSyncedFlagsUseCase
        let state = stateUseCase.execute()
        state.connectionState.sink { [weak self] value in
            self?.connectionState = value
        }.store(in: &cancellables)
        state.discoveredFiles.sink { [weak self] value in
            self?.discoveredFiles = value
        }.store(in: &cancellables)
        state.lastSyncDate.sink { [weak self] value in
            self?.lastSyncDate = value
        }.store(in: &cancellables)
        syncPipeline.progress.sink { [weak self] value in
            self?.pipelineProgress = value
        }.store(in: &cancellables)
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
            if let current, !current.isEmpty {
                return String(
                    format: NSLocalizedString("Downloading %@ (%d of %d)…", comment: ""),
                    current,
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
                current
            )
        case .exportingToHealthKit(let current, _):
            return String(
                format: NSLocalizedString("Exporting %@ to HealthKit…", comment: ""),
                current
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
