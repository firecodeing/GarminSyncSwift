import Combine
import Foundation

// sourcery: AutoMockable
@MainActor
protocol SyncPipelineProtocol: AnyObject {
    var progress: AnyPublisher<PipelineProgress, Never> { get }
    func execute()
}

// sourcery: AutoMockable
@MainActor
final class SyncPipeline: SyncPipelineProtocol {
    private let fileSyncRepository: GarminFileSyncRepository
    private let progressSubject = CurrentValueSubject<PipelineProgress, Never>(
        PipelineProgress(stage: .idle, stageFraction: 0, overallFraction: 0)
    )
    private var cancellables: Set<AnyCancellable> = []
    private var totalFiles = 0
    private var processedFiles = 0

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

    // MARK: - Event handlers

    private func handleSyncState(_ state: GarminSyncState) {
        switch state {
        case .idle:
            emitProgress(stage: .idle, stageFraction: 0, overallFraction: 0)
        case .requestingFileList:
            totalFiles = 0
            processedFiles = 0
            emitProgress(stage: .requestingFiles, stageFraction: 0, overallFraction: 0.1)
        case .fileListReceived(let count):
            // The reported count is cumulative and monotonic within a sync
            // session: pagination pages and item-added notifications extend
            // the total instead of restarting it, so the processed counter
            // must survive every update.
            let grew = count > totalFiles
            totalFiles = count
            if processedFiles >= totalFiles {
                emitProgress(stage: .completed, stageFraction: 1, overallFraction: 1)
            } else if grew {
                emitProgress(stage: .downloadingFiles(total: count), stageFraction: 0, overallFraction: 0.2)
            }
        case .failed(let error):
            emitProgress(stage: .failed(error), stageFraction: 0, overallFraction: 0)
        }
    }

    private func handleDownloadProgress(_ progress: DownloadProgress?) {
        guard let progress, totalFiles > 0 else { return }
        let stageFraction = progress.fraction
        let overallFraction = 0.2 + 0.4 * stageFraction
        emitProgress(
            stage: .downloadingFiles(total: totalFiles),
            stageFraction: stageFraction,
            overallFraction: overallFraction
        )
    }

    private func handleFileProcessingEvent(_ event: FileProcessingEvent) {
        switch event {
        case .downloaded(let fileName):
            emitProgress(
                stage: .processingLocally(current: fileName, total: totalFiles),
                stageFraction: 0,
                overallFraction: 0.6
            )
        case .persistedLocally(let fileName):
            emitProgress(
                stage: .processingLocally(current: fileName, total: totalFiles),
                stageFraction: 0.5,
                overallFraction: 0.7
            )
        case .exportedToHealthKit(let fileName):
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
            emitProgress(stage: .failed(error), stageFraction: 0, overallFraction: 0)
        }
    }

    private func emitProgress(stage: PipelineStage, stageFraction: Double, overallFraction: Double) {
        progressSubject.send(PipelineProgress(
            stage: stage,
            stageFraction: stageFraction,
            overallFraction: overallFraction
        ))
    }
}
