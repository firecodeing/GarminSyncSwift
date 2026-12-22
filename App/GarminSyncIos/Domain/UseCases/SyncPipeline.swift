import Foundation
import GarminCore
import OSLog
import Synchronization

// sourcery: AutoMockable
protocol SyncPipelineUseCaseProtocol: AnyObject, Sendable {
    var progress: AsyncStream<PipelineProgress> { get }
    func execute() async
    func stopSync() async
}

// sourcery: AutoMockable
/// Aggregates the file-sync repository's streams into pipeline progress.
///
/// Not Main-actor-isolated: the repository streams are consumed by
/// long-lived `Task { @concurrent }` subscriptions (a justified task: a
/// long-lived stream subscription), and every handler serializes through
/// `stateMutex`, so the aggregation state has a single logical writer even
/// though three tasks feed it. Progress is republished through an async
/// stream with replay semantics, consumed by Main-actor consumers.
final class SyncPipelineUseCase: SyncPipelineUseCaseProtocol {
    private let fileSyncRepository: any GarminFileSyncRepository
    private let logger = SyncLogger(category: "pipeline")
    private let progressStorage = StreamState<PipelineProgress>(
        PipelineProgress(stage: .idle, stageFraction: 0, overallFraction: 0)
    )

    var progress: AsyncStream<PipelineProgress> {
        progressStorage.stream
    }

    private struct AggregationState: Sendable {
        var totalFiles = 0
        var processedFiles = 0
        /// Files downloaded in phase 1 (download everything first); the import
        /// phase processes them afterwards, incrementing `processedFiles`.
        var downloadedFiles = 0
        /// Terminal failure of the current sync session. While set, every
        /// non-failure event emits nothing, so the last emitted stage stays
        /// .failed and the dashboard is not busy. Reset when a new session starts.
        var latchedFailure: GarminSyncError? = nil
        var currentProgress = PipelineProgress(stage: .idle, stageFraction: 0, overallFraction: 0)
    }

    private let stateMutex = Mutex<AggregationState>(AggregationState())

    init(fileSyncRepository: any GarminFileSyncRepository) {
        self.fileSyncRepository = fileSyncRepository
        // Long-lived stream subscriptions (a justified task: a long-lived
        // stream subscription). Every handler serializes through
        // `stateMutex`, so the aggregation state has a single logical writer
        // even though three tasks feed it. The tasks capture only `Sendable`
        // values and a weak handle to the pipeline, so they need no
        // Main-actor entry; once the pipeline is gone the handlers are
        // no-ops.
        Task { @concurrent [weak self] in
            for await syncState in fileSyncRepository.syncState {
                self?.handleSyncState(syncState)
            }
        }
        Task { @concurrent [weak self] in
            for await progress in fileSyncRepository.downloadProgress {
                self?.handleDownloadProgress(progress)
            }
        }
        Task { @concurrent [weak self] in
            for await event in fileSyncRepository.fileProcessingEvents {
                self?.handleFileProcessingEvent(event)
            }
        }
    }

    func execute() async {
        await fileSyncRepository.requestFileList()
    }

    /// Graceful stop of the current sync session: the repository drops the
    /// queued items and ends the session idle at the drain, so the pipeline
    /// returns to .idle without a failure.
    func stopSync() async {
        await fileSyncRepository.requestStopSync()
    }

    // MARK: - Event handlers (serialized through `stateMutex`)

    private func handleSyncState(_ syncState: GarminSyncState) {
        stateMutex.withLock { state in
            switch syncState {
            case .idle:
                resetSession(in: &state)
                emitProgress(in: &state, stage: .idle, stageFraction: 0, overallFraction: 0)
            case .requestingFileList:
                resetSession(in: &state)
                emitProgress(in: &state, stage: .requestingFiles, stageFraction: 0, overallFraction: 0.1)
            case .fileListReceived(let count):
                if isFailureLatched(state, context: "fileListReceived(\(count))") { return }
                // The reported count is cumulative and monotonic within a sync
                // session: pagination pages and item-added notifications extend
                // the total instead of restarting it, so the processed counter
                // must survive every update.
                let grew = count > state.totalFiles
                state.totalFiles = count
                if state.processedFiles >= state.totalFiles {
                    emitProgress(in: &state, stage: .completed, stageFraction: 1, overallFraction: 1)
                } else if grew {
                    // A growing list arrives during the download phase: the
                    // completed count of the downloading stage is the number of
                    // files downloaded, not the imports (which run after the
                    // queue drained).
                    emitProgress(
                        in: &state,
                        stage: .downloadingFiles(total: count, current: nil, completed: state.downloadedFiles),
                        stageFraction: 0,
                        overallFraction: 0.2
                    )
                }
            case .failed(let error):
                latchFailure(in: &state, error: error)
            }
        }
    }

    private func handleDownloadProgress(_ progress: DownloadProgress?) {
        stateMutex.withLock { state in
            if isFailureLatched(state, context: "downloadProgress") { return }
            guard let progress, state.totalFiles > 0 else { return }
            let stageFraction = progress.fraction
            let overallFraction = 0.2 + 0.4 * stageFraction
            emitProgress(
                in: &state,
                stage: .downloadingFiles(
                    total: state.totalFiles,
                    current: progress.fileName,
                    completed: state.downloadedFiles
                ),
                stageFraction: stageFraction,
                overallFraction: overallFraction
            )
        }
    }

    private func handleFileProcessingEvent(_ event: FileProcessingEvent) {
        stateMutex.withLock { state in
            switch event {
            case .downloaded(let fileName):
                if isFailureLatched(state, context: "event downloaded(\(fileName))") { return }
                // Phase 1: the file is downloaded and saved locally; the import
                // (persist, HealthKit) starts once the whole queue drained.
                state.downloadedFiles += 1
                let stageFraction = state.totalFiles > 0
                    ? Double(state.downloadedFiles) / Double(state.totalFiles)
                    : 0
                emitProgress(
                    in: &state,
                    stage: .downloadingFiles(
                        total: state.totalFiles,
                        current: fileName,
                        completed: state.downloadedFiles
                    ),
                    stageFraction: stageFraction,
                    overallFraction: 0.2 + 0.4 * stageFraction
                )
            case .persistedLocally(let fileName):
                if isFailureLatched(state, context: "event persistedLocally(\(fileName))") { return }
                emitProgress(
                    in: &state,
                    stage: .processingLocally(current: fileName, total: state.totalFiles),
                    stageFraction: 0.5,
                    overallFraction: 0.7
                )
            case .exportedToHealthKit(let fileName):
                if isFailureLatched(state, context: "event exportedToHealthKit(\(fileName))") { return }
                state.processedFiles += 1
                let stageFraction = state.totalFiles > 0
                    ? Double(state.processedFiles) / Double(state.totalFiles)
                    : 1
                let overallFraction = 0.7 + 0.3 * stageFraction
                if state.processedFiles >= state.totalFiles {
                    emitProgress(in: &state, stage: .completed, stageFraction: 1, overallFraction: 1)
                } else {
                    emitProgress(
                        in: &state,
                        stage: .exportingToHealthKit(current: fileName, total: state.totalFiles),
                        stageFraction: stageFraction,
                        overallFraction: overallFraction
                    )
                }
            case .failed(_, let error):
                latchFailure(in: &state, error: error)
            case .allFilesProcessed:
                if isFailureLatched(state, context: "event allFilesProcessed") { return }
                // Android has no failed-file summary (B1): the sync completes at
                // drain even with failed files, unless the pipeline already
                // reached .completed (for example an empty file list), avoiding a
                // duplicate completion.
                guard state.currentProgress.stage != .completed else {
                    logger.log(level: .default, "event allFilesProcessed: already completed, suppressed")
                    return
                }
                emitProgress(in: &state, stage: .completed, stageFraction: 1, overallFraction: 1)
            }
        }
    }

    // MARK: - State transitions (caller holds `stateMutex`)

    /// Returns true if a failure is latched, logging a suppression message
    /// for the given context.
    private func isFailureLatched(_ state: AggregationState, context: String) -> Bool {
        guard state.latchedFailure != nil else { return false }
        logger.log(level: .default, "\(context): suppressed (failure latched)")
        return true
    }

    /// Latches the terminal failure of the session and emits it exactly
    /// once. The first failure of a session is emitted; later failures in
    /// the same session are dropped so the dashboard presents a single
    /// alert instead of one per failed file.
    private func latchFailure(in state: inout AggregationState, error: GarminSyncError) {
        guard state.latchedFailure == nil else {
            logger.log(level: .error, "latchFailure: \(error) suppressed (already latched)")
            return
        }
        logger.log(level: .error, "latchFailure: first failure \(error)")
        state.latchedFailure = error
        emitProgress(in: &state, stage: .failed(error), stageFraction: 0, overallFraction: 0)
    }

    /// Starts a clean session: the latch and both counters are reset so a
    /// fully successful sync can reach .completed again.
    private func resetSession(in state: inout AggregationState) {
        logger.log(level: .default, "resetSession: clearing latch and counters")
        state.latchedFailure = nil
        state.totalFiles = 0
        state.processedFiles = 0
        state.downloadedFiles = 0
    }

    /// Caller holds `stateMutex`; the stream yield takes its own mutex, so
    /// there is no lock-order inversion.
    private func emitProgress(
        in state: inout AggregationState,
        stage: PipelineStage,
        stageFraction: Double,
        overallFraction: Double
    ) {
        logger.log(level: .default, "emitProgress: \(String(describing: stage))")
        let progress = PipelineProgress(
            stage: stage,
            stageFraction: stageFraction,
            overallFraction: overallFraction
        )
        state.currentProgress = progress
        progressStorage.value = progress
    }
}
