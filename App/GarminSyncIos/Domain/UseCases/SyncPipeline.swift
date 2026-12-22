import Combine
import Foundation
import OSLog

// sourcery: AutoMockable
@MainActor
protocol SyncPipelineUseCaseProtocol: AnyObject {
    var progress: AnyPublisher<PipelineProgress, Never> { get }
    func execute()
    func stopSync()
}

// sourcery: AutoMockable
@MainActor
final class SyncPipelineUseCase: SyncPipelineUseCaseProtocol {
    private let fileSyncRepository: GarminFileSyncRepository
    private let logger = Logger(subsystem: "com.garminsync.GarminSyncIos", category: "pipeline")
    private let progressSubject = CurrentValueSubject<PipelineProgress, Never>(
        PipelineProgress(stage: .idle, stageFraction: 0, overallFraction: 0)
    )
    private var cancellables: Set<AnyCancellable> = []
    private var totalFiles = 0
    private var processedFiles = 0
    /// Files downloaded in phase 1 (download everything first); the import
    /// phase processes them afterwards, incrementing `processedFiles`.
    private var downloadedFiles = 0
    /// Terminal failure of the current sync session. While set, every
    /// non-failure event emits nothing, so the last emitted stage stays
    /// .failed and the dashboard is not busy. Reset when a new session starts.
    private var latchedFailure: GarminSyncError?

    var progress: AnyPublisher<PipelineProgress, Never> {
        progressSubject.eraseToAnyPublisher()
    }

    init(fileSyncRepository: GarminFileSyncRepository) {
        self.fileSyncRepository = fileSyncRepository

        fileSyncRepository.syncState
            .sink { [weak self] state in
                self?.handleSyncState(state)
            }
            .store(in: &cancellables)

        fileSyncRepository.downloadProgress
            .sink { [weak self] progress in
                self?.handleDownloadProgress(progress)
            }
            .store(in: &cancellables)

        fileSyncRepository.fileProcessingEvents
            .sink { [weak self] event in
                self?.handleFileProcessingEvent(event)
            }
            .store(in: &cancellables)
    }

    func execute() {
        fileSyncRepository.requestFileList()
    }

    /// Graceful stop of the current sync session: the repository drops the
    /// queued items and ends the session idle at the drain, so the pipeline
    /// returns to .idle without a failure.
    func stopSync() {
        fileSyncRepository.requestStopSync()
    }

    // MARK: - Event handlers

    private func handleSyncState(_ state: GarminSyncState) {
        switch state {
        case .idle:
            resetSession()
            emitProgress(stage: .idle, stageFraction: 0, overallFraction: 0)
        case .requestingFileList:
            resetSession()
            emitProgress(stage: .requestingFiles, stageFraction: 0, overallFraction: 0.1)
        case .fileListReceived(let count):
            guard latchedFailure == nil else {
                logger.log(level: .default, "fileListReceived(\(count)): suppressed (failure latched)")
                return
            }
            // The reported count is cumulative and monotonic within a sync
            // session: pagination pages and item-added notifications extend
            // the total instead of restarting it, so the processed counter
            // must survive every update.
            let grew = count > totalFiles
            totalFiles = count
            if processedFiles >= totalFiles {
                emitProgress(stage: .completed, stageFraction: 1, overallFraction: 1)
            } else if grew {
                // A growing list arrives during the download phase: the
                // completed count of the downloading stage is the number of
                // files downloaded, not the imports (which run after the
                // queue drained).
                emitProgress(
                    stage: .downloadingFiles(total: count, current: nil, completed: downloadedFiles),
                    stageFraction: 0,
                    overallFraction: 0.2
                )
            }
        case .failed(let error):
            latchFailure(error)
        }
    }

    private func handleDownloadProgress(_ progress: DownloadProgress?) {
        guard latchedFailure == nil else {
            logger.log(level: .default, "downloadProgress: suppressed (failure latched)")
            return
        }
        guard let progress, totalFiles > 0 else { return }
        let stageFraction = progress.fraction
        let overallFraction = 0.2 + 0.4 * stageFraction
        emitProgress(
            stage: .downloadingFiles(total: totalFiles, current: progress.fileName, completed: downloadedFiles),
            stageFraction: stageFraction,
            overallFraction: overallFraction
        )
    }

    private func handleFileProcessingEvent(_ event: FileProcessingEvent) {
        switch event {
        case .downloaded(let fileName):
            guard latchedFailure == nil else {
                logger.log(level: .default, "event downloaded(\(fileName)): suppressed (failure latched)")
                return
            }
            // Phase 1: the file is downloaded and saved locally; the import
            // (persist, HealthKit) starts once the whole queue drained.
            downloadedFiles += 1
            let stageFraction = totalFiles > 0 ? Double(downloadedFiles) / Double(totalFiles) : 0
            emitProgress(
                stage: .downloadingFiles(total: totalFiles, current: fileName, completed: downloadedFiles),
                stageFraction: stageFraction,
                overallFraction: 0.2 + 0.4 * stageFraction
            )
        case .persistedLocally(let fileName):
            guard latchedFailure == nil else {
                logger.log(level: .default, "event persistedLocally(\(fileName)): suppressed (failure latched)")
                return
            }
            emitProgress(
                stage: .processingLocally(current: fileName, total: totalFiles),
                stageFraction: 0.5,
                overallFraction: 0.7
            )
        case .exportedToHealthKit(let fileName):
            guard latchedFailure == nil else {
                logger.log(level: .default, "event exportedToHealthKit(\(fileName)): suppressed (failure latched)")
                return
            }
            processedFiles += 1
            let stageFraction = totalFiles > 0 ? Double(processedFiles) / Double(totalFiles) : 1
            let overallFraction = 0.7 + 0.3 * stageFraction
            if processedFiles >= totalFiles {
                emitProgress(stage: .completed, stageFraction: 1, overallFraction: 1)
            } else {
                emitProgress(
                    stage: .exportingToHealthKit(current: fileName, total: totalFiles),
                    stageFraction: stageFraction,
                    overallFraction: overallFraction
                )
            }
        case .failed(_, let error):
            latchFailure(error)
        case .allFilesProcessed:
            guard latchedFailure == nil else {
                logger.log(level: .default, "event allFilesProcessed: suppressed (failure latched)")
                return
            }
            // Android has no failed-file summary (B1): the sync completes at
            // drain even with failed files, unless the pipeline already
            // reached .completed (for example an empty file list), avoiding a
            // duplicate completion.
            guard progressSubject.value.stage != .completed else {
                logger.log(level: .default, "event allFilesProcessed: already completed, suppressed")
                return
            }
            emitProgress(stage: .completed, stageFraction: 1, overallFraction: 1)
        }
    }

    /// Latches the terminal failure of the session and emits it exactly
    /// once. The first failure of a session is emitted; later failures in
    /// the same session are dropped so the dashboard presents a single
    /// alert instead of one per failed file.
    private func latchFailure(_ error: GarminSyncError) {
        guard latchedFailure == nil else {
            logger.log(level: .default, "latchFailure: \(error) suppressed (already latched)")
            return
        }
        logger.log(level: .error, "latchFailure: first failure \(error)")
        latchedFailure = error
        emitProgress(stage: .failed(error), stageFraction: 0, overallFraction: 0)
    }

    /// Starts a clean session: the latch and both counters are reset so a
    /// fully successful sync can reach .completed again.
    private func resetSession() {
        logger.log(level: .default, "resetSession: clearing latch and counters")
        latchedFailure = nil
        totalFiles = 0
        processedFiles = 0
        downloadedFiles = 0
    }

    private func emitProgress(stage: PipelineStage, stageFraction: Double, overallFraction: Double) {
        logger.log(level: .default, "emitProgress: \(String(describing: stage))")
        progressSubject.send(PipelineProgress(
            stage: stage,
            stageFraction: stageFraction,
            overallFraction: overallFraction
        ))
    }
}
