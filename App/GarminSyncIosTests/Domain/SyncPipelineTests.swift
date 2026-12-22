import Combine
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct SyncPipelineTests {
    @Test
    func twoPhaseFlowDownloadsAllBeforeImporting() {
        let (pipeline, syncStateSubject, _, fileProcessingEventsSubject) = makePipeline()
        var stages: [PipelineStage] = []
        let cancellable = pipeline.progress.sink { stages.append($0.stage) }

        syncStateSubject.send(.requestingFileList)
        syncStateSubject.send(.fileListReceived(2))
        // Phase 1: both files download before any import starts.
        fileProcessingEventsSubject.send(.downloaded(fileName: "Metrics"))
        fileProcessingEventsSubject.send(.downloaded(fileName: "Activity"))
        // Phase 2: imports run only after the queue drained.
        fileProcessingEventsSubject.send(.persistedLocally(fileName: "Metrics"))
        fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Metrics"))

        // No completion before the drain confirmation: the first export
        // must not complete the session.
        #expect(!stages.contains(.completed))
        #expect(stages.contains(.downloadingFiles(total: 2, current: "Activity", completed: 2)))
        #expect(stages.last == .exportingToHealthKit(current: "Metrics", total: 2))

        fileProcessingEventsSubject.send(.persistedLocally(fileName: "Activity"))
        fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity"))
        // Even with every file exported, completion waits for the drain.
        #expect(!stages.contains(.completed))

        fileProcessingEventsSubject.send(.allFilesProcessed)
        #expect(stages.last == .completed)
        cancellable.cancel()
    }

    @Test
    func midSyncUnchangedCountUpdateDoesNotResetProgress() {
        let (pipeline, syncStateSubject, _, fileProcessingEventsSubject) = makePipeline()
        var stages: [PipelineStage] = []
        let cancellable = pipeline.progress.sink { stages.append($0.stage) }

        syncStateSubject.send(.requestingFileList)
        syncStateSubject.send(.fileListReceived(2))
        fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity"))
        // A mid-sync update repeats the same cumulative count: it must not
        // emit another downloading stage.
        syncStateSubject.send(.fileListReceived(2))
        fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity 2"))

        // Exports alone never complete the session.
        #expect(!stages.contains(.completed))
        let downloadingStages = stages.filter { stage in
            if case .downloadingFiles = stage { return true }
            return false
        }
        #expect(downloadingStages.count == 1)

        fileProcessingEventsSubject.send(.allFilesProcessed)
        #expect(stages.last == .completed)
        cancellable.cancel()
    }

    @Test
    func paginationPageWithLargerCountStillCompletes() {
        let (pipeline, syncStateSubject, _, fileProcessingEventsSubject) = makePipeline()
        var stages: [PipelineStage] = []
        let cancellable = pipeline.progress.sink { stages.append($0.stage) }

        syncStateSubject.send(.requestingFileList)
        syncStateSubject.send(.fileListReceived(2))
        fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity"))
        // A pagination page extends the cumulative total after an export.
        syncStateSubject.send(.fileListReceived(3))
        fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity 2"))
        fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity 3"))

        #expect(!stages.contains(.completed))
        #expect(stages.contains(.downloadingFiles(total: 3, current: nil, completed: 0)))

        fileProcessingEventsSubject.send(.allFilesProcessed)
        #expect(stages.last == .completed)
        cancellable.cancel()
    }

    @Test
    func newFileDiscoveredMidSyncExtendsTotalAndCompletesAtDrain() {
        let (pipeline, syncStateSubject, _, fileProcessingEventsSubject) = makePipeline()
        var stages: [PipelineStage] = []
        let cancellable = pipeline.progress.sink { stages.append($0.stage) }

        syncStateSubject.send(.requestingFileList)
        syncStateSubject.send(.fileListReceived(1))
        fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity"))
        // A newly discovered file arrives while the first export finished.
        syncStateSubject.send(.fileListReceived(2))
        fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity 2"))

        #expect(stages.contains(.downloadingFiles(total: 2, current: nil, completed: 0)))
        #expect(!stages.contains(.completed))

        fileProcessingEventsSubject.send(.allFilesProcessed)
        #expect(stages.last == .completed)
        cancellable.cancel()
    }

    @Test
    func emptyListCompletesAtDrainConfirmation() {
        let (pipeline, syncStateSubject, _, fileProcessingEventsSubject) = makePipeline()
        var stages: [PipelineStage] = []
        let cancellable = pipeline.progress.sink { stages.append($0.stage) }

        syncStateSubject.send(.requestingFileList)
        syncStateSubject.send(.fileListReceived(0))
        // An empty file list emits no progress of its own.
        #expect(stages.count == 1)
        #expect(!stages.contains { stage in
            if case .downloadingFiles = stage { return true }
            return false
        })

        // The drain confirmation completes the session.
        fileProcessingEventsSubject.send(.allFilesProcessed)
        #expect(stages.last == .completed)
        cancellable.cancel()
    }

    @Test
    func failureLatchesTerminalStageAgainstLaterEvents() {
        let (pipeline, syncStateSubject, downloadProgressSubject, fileProcessingEventsSubject) = makePipeline()
        var stages: [PipelineStage] = []
        let cancellable = pipeline.progress.sink { stages.append($0.stage) }

        syncStateSubject.send(.requestingFileList)
        syncStateSubject.send(.fileListReceived(2))
        fileProcessingEventsSubject.send(
            .failed(fileName: "Activity", error: .fileProcessingFailed(fileName: "Activity"))
        )
        let stageCountAtFailure = stages.count

        // The failed session keeps delivering events; while the failure is
        // latched they emit nothing, so .failed stays the last stage and no
        // .completed overwrites it.
        fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity"))
        fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity 2"))
        syncStateSubject.send(.fileListReceived(2))
        downloadProgressSubject.send(DownloadProgress(fileName: "Activity", bytesReceived: 50, totalBytes: 100))

        #expect(stages.count == stageCountAtFailure)
        #expect(stages.last == .failed(.fileProcessingFailed(fileName: "Activity")))
        #expect(!stages.contains(.completed))

        // A later failure in the same session neither re-emits nor replaces
        // the latched error: the first failure stays the visible one.
        fileProcessingEventsSubject.send(
            .failed(fileName: "Activity 2", error: .connectionFailed(deviceName: nil))
        )
        #expect(stages.count == stageCountAtFailure)
        #expect(stages.last == .failed(.fileProcessingFailed(fileName: "Activity")))
        cancellable.cancel()
    }

    @Test
    func multipleFailedFileEventsEmitFailedStageOnce() {
        let (pipeline, syncStateSubject, _, fileProcessingEventsSubject) = makePipeline()
        var stages: [PipelineStage] = []
        let cancellable = pipeline.progress.sink { stages.append($0.stage) }

        syncStateSubject.send(.requestingFileList)
        syncStateSubject.send(.fileListReceived(3))
        // Three files fail in one session: the terminal .failed stage must
        // be emitted exactly once, carrying the first failure.
        fileProcessingEventsSubject.send(
            .failed(fileName: "Activity", error: .fileProcessingFailed(fileName: "Activity"))
        )
        fileProcessingEventsSubject.send(
            .failed(fileName: "Activity 2", error: .fileProcessingFailed(fileName: "Activity 2"))
        )
        fileProcessingEventsSubject.send(
            .failed(fileName: "Activity 3", error: .fileProcessingFailed(fileName: "Activity 3"))
        )

        let failedStages = stages.filter { stage in
            if case .failed = stage { return true }
            return false
        }
        #expect(failedStages.count == 1)
        #expect(stages.last == .failed(.fileProcessingFailed(fileName: "Activity")))
        cancellable.cancel()
    }

    @Test
    func syncStateFailureAlsoLatchesTerminalStage() {
        let (pipeline, syncStateSubject, _, fileProcessingEventsSubject) = makePipeline()
        var stages: [PipelineStage] = []
        let cancellable = pipeline.progress.sink { stages.append($0.stage) }

        syncStateSubject.send(.requestingFileList)
        syncStateSubject.send(.fileListReceived(1))
        syncStateSubject.send(.failed(.connectionFailed(deviceName: "Watch")))
        fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity"))

        #expect(stages.last == .failed(.connectionFailed(deviceName: "Watch")))
        #expect(!stages.contains(.completed))
        cancellable.cancel()
    }

    @Test
    func newSessionAfterFailureCompletesNormally() {
        let (pipeline, syncStateSubject, _, fileProcessingEventsSubject) = makePipeline()
        var stages: [PipelineStage] = []
        let cancellable = pipeline.progress.sink { stages.append($0.stage) }

        syncStateSubject.send(.requestingFileList)
        syncStateSubject.send(.fileListReceived(2))
        fileProcessingEventsSubject.send(
            .failed(fileName: "Activity", error: .fileProcessingFailed(fileName: "Activity"))
        )
        // The failed session keeps delivering events; they must not complete it.
        fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity"))
        fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity 2"))

        // A new session starts clean and completes normally at the drain.
        syncStateSubject.send(.requestingFileList)
        syncStateSubject.send(.fileListReceived(1))
        fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity"))
        #expect(!stages.contains(.completed))
        fileProcessingEventsSubject.send(.allFilesProcessed)

        #expect(stages.last == .completed)
        #expect(stages.filter { $0 == .completed }.count == 1)
        cancellable.cancel()
    }

    @Test
    func stopSyncForwardsToRepositoryRequestStopSync() {
        let (pipeline, repository, _, _) = makePipelineWithRepository()

        pipeline.stopSync()

        #expect(repository.requestStopSyncVoidCallsCount == 1)
    }

    @Test
    func stoppedSessionEndsIdleAndSubsequentSessionCompletes() {
        let (pipeline, _, syncStateSubject, fileProcessingEventsSubject) = makePipelineWithRepository()
        var stages: [PipelineStage] = []
        let cancellable = pipeline.progress.sink { stages.append($0.stage) }

        syncStateSubject.send(.requestingFileList)
        syncStateSubject.send(.fileListReceived(2))

        // The stopped session drains into .idle: no .completed and no
        // latched .failed stage.
        syncStateSubject.send(.idle)

        #expect(stages.last == .idle)
        #expect(!stages.contains(.completed))
        #expect(!stages.contains { stage in
            if case .failed = stage { return true }
            return false
        })

        // A subsequent session starts clean and reaches .completed at the drain.
        syncStateSubject.send(.requestingFileList)
        syncStateSubject.send(.fileListReceived(1))
        fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity"))
        fileProcessingEventsSubject.send(.allFilesProcessed)

        #expect(stages.last == .completed)
        cancellable.cancel()
    }

    private func makePipelineWithRepository() -> (
        SyncPipelineUseCase,
        GarminFileSyncRepositoryMock,
        PassthroughSubject<GarminSyncState, Never>,
        PassthroughSubject<FileProcessingEvent, Never>
    ) {
        let repository = GarminFileSyncRepositoryMock()
        let syncStateSubject = PassthroughSubject<GarminSyncState, Never>()
        let downloadProgressSubject = PassthroughSubject<DownloadProgress?, Never>()
        let fileProcessingEventsSubject = PassthroughSubject<FileProcessingEvent, Never>()
        repository.underlyingSyncState = syncStateSubject.eraseToAnyPublisher()
        repository.underlyingDownloadProgress = downloadProgressSubject.eraseToAnyPublisher()
        repository.underlyingFileProcessingEvents = fileProcessingEventsSubject.eraseToAnyPublisher()
        let pipeline = SyncPipelineUseCase(fileSyncRepository: repository)
        return (pipeline, repository, syncStateSubject, fileProcessingEventsSubject)
    }

    private func makePipeline() -> (
        SyncPipelineUseCase,
        PassthroughSubject<GarminSyncState, Never>,
        PassthroughSubject<DownloadProgress?, Never>,
        PassthroughSubject<FileProcessingEvent, Never>
    ) {
        let repository = GarminFileSyncRepositoryMock()
        let syncStateSubject = PassthroughSubject<GarminSyncState, Never>()
        let downloadProgressSubject = PassthroughSubject<DownloadProgress?, Never>()
        let fileProcessingEventsSubject = PassthroughSubject<FileProcessingEvent, Never>()
        repository.underlyingSyncState = syncStateSubject.eraseToAnyPublisher()
        repository.underlyingDownloadProgress = downloadProgressSubject.eraseToAnyPublisher()
        repository.underlyingFileProcessingEvents = fileProcessingEventsSubject.eraseToAnyPublisher()
        let pipeline = SyncPipelineUseCase(fileSyncRepository: repository)
        return (pipeline, syncStateSubject, downloadProgressSubject, fileProcessingEventsSubject)
    }

    @Test
    func emptyFailureDrainCompletesSync() {
        let (pipeline, syncStateSubject, _, fileProcessingEventsSubject) = makePipeline()
        var stages: [PipelineStage] = []
        let cancellable = pipeline.progress.sink { stages.append($0.stage) }

        syncStateSubject.send(.requestingFileList)
        syncStateSubject.send(.fileListReceived(1))
        // The download queue drained with no failed files: the sync completes.
        fileProcessingEventsSubject.send(.allFilesProcessed)

        #expect(stages.last == .completed)
        cancellable.cancel()
    }

    @Test
    func drainWithoutFailedFileSummaryCompletesSync() {
        let (pipeline, syncStateSubject, _, fileProcessingEventsSubject) = makePipeline()
        var stages: [PipelineStage] = []
        let cancellable = pipeline.progress.sink { stages.append($0.stage) }

        syncStateSubject.send(.requestingFileList)
        syncStateSubject.send(.fileListReceived(2))
        // B1: Android has no failed-file summary — per-file failures are
        // log-only and the drain event carries no failure list, so the sync
        // completes instead of latching a failure stage.
        fileProcessingEventsSubject.send(.allFilesProcessed)

        #expect(stages.last == .completed)
        #expect(!stages.contains { stage in
            if case .failed = stage { return true }
            return false
        })

        // A repeated drain event does not emit a duplicate completion.
        let stageCountAtDrain = stages.count
        fileProcessingEventsSubject.send(.allFilesProcessed)
        #expect(stages.count == stageCountAtDrain)
        cancellable.cancel()
    }

    @Test
    func drainAfterCompletedDoesNotDuplicateCompletion() {
        let (pipeline, syncStateSubject, _, fileProcessingEventsSubject) = makePipeline()
        var stages: [PipelineStage] = []
        let cancellable = pipeline.progress.sink { stages.append($0.stage) }

        syncStateSubject.send(.requestingFileList)
        // An empty file list emits nothing on its own.
        syncStateSubject.send(.fileListReceived(0))
        #expect(!stages.contains(.completed))

        // The first drain confirmation completes the session.
        fileProcessingEventsSubject.send(.allFilesProcessed)
        #expect(stages.last == .completed)

        // A repeated drain event is suppressed by the session-over latch.
        let stageCountAtCompletion = stages.count
        fileProcessingEventsSubject.send(.allFilesProcessed)

        #expect(stages.count == stageCountAtCompletion)
        #expect(stages.filter { $0 == .completed }.count == 1)
        cancellable.cancel()
    }

    @Test
    func completionWaitsForDrainConfirmation() {
        let (pipeline, syncStateSubject, _, fileProcessingEventsSubject) = makePipeline()
        var stages: [PipelineStage] = []
        let cancellable = pipeline.progress.sink { stages.append($0.stage) }

        syncStateSubject.send(.requestingFileList)
        syncStateSubject.send(.fileListReceived(2))
        fileProcessingEventsSubject.send(.downloaded(fileName: "Metrics"))
        fileProcessingEventsSubject.send(.downloaded(fileName: "Activity"))
        fileProcessingEventsSubject.send(.persistedLocally(fileName: "Metrics"))
        fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Metrics"))
        fileProcessingEventsSubject.send(.persistedLocally(fileName: "Activity"))
        fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity"))

        // Every counter reached its total, but without the service's drain
        // confirmation the session must not complete.
        #expect(!stages.contains(.completed))
        #expect(stages.last == .exportingToHealthKit(current: "Activity", total: 2))
        cancellable.cancel()
    }

    @Test
    func latePageAfterCompletionIsIgnored() {
        let (pipeline, syncStateSubject, downloadProgressSubject, fileProcessingEventsSubject) = makePipeline()
        var stages: [PipelineStage] = []
        let cancellable = pipeline.progress.sink { stages.append($0.stage) }

        syncStateSubject.send(.requestingFileList)
        syncStateSubject.send(.fileListReceived(1))
        fileProcessingEventsSubject.send(.allFilesProcessed)
        #expect(stages.last == .completed)
        let stageCountAtCompletion = stages.count

        // Decision D3: late pages and events of the finished session emit
        // nothing and the stage stays .completed.
        syncStateSubject.send(.fileListReceived(3))
        downloadProgressSubject.send(DownloadProgress(fileName: "Late", bytesReceived: 50, totalBytes: 100))
        fileProcessingEventsSubject.send(.downloaded(fileName: "Late"))
        fileProcessingEventsSubject.send(.persistedLocally(fileName: "Late"))
        fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Late"))
        fileProcessingEventsSubject.send(.allFilesProcessed)

        #expect(stages.count == stageCountAtCompletion)
        #expect(stages.last == .completed)
        cancellable.cancel()
    }

    @Test
    func latePageDuringImportReopensDownloading() {
        let (pipeline, syncStateSubject, _, fileProcessingEventsSubject) = makePipeline()
        var stages: [PipelineStage] = []
        let cancellable = pipeline.progress.sink { stages.append($0.stage) }

        syncStateSubject.send(.requestingFileList)
        syncStateSubject.send(.fileListReceived(1))
        fileProcessingEventsSubject.send(.downloaded(fileName: "Metrics"))
        fileProcessingEventsSubject.send(.persistedLocally(fileName: "Metrics"))
        fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Metrics"))

        // A late page arrives during the import phase: the total grows and
        // the pipeline reflects downloading progress again.
        syncStateSubject.send(.fileListReceived(2))
        #expect(stages.last == .downloadingFiles(total: 2, current: nil, completed: 1))
        #expect(!stages.contains(.completed))

        // Completion still waits for the drain confirmation.
        fileProcessingEventsSubject.send(.allFilesProcessed)
        #expect(stages.last == .completed)
        cancellable.cancel()
    }
}
