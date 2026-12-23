import Foundation
import Testing
@testable import Domain

struct SyncPipelineTests {
    // MARK: - Two-phase flow

    @Test
    func twoPhaseFlowDownloadsAllBeforeImporting() async {
        let fixture = await makePipeline()

        #expect(await sendSyncState(fixture, .requestingFileList, expect: .requestingFiles))
        #expect(
            await sendSyncState(
                fixture, .fileListReceived(2), expect: .downloadingFiles(total: 2, current: nil, completed: 0)
            )
        )
        // Phase 1: both files download before any import starts.
        #expect(
            await sendEvent(
                fixture, .downloaded(fileType: .metrics),
                expect: .downloadingFiles(total: 2, current: .metrics, completed: 1)
            )
        )
        #expect(
            await sendEvent(
                fixture, .downloaded(fileType: .activity),
                expect: .downloadingFiles(total: 2, current: .activity, completed: 2)
            )
        )
        // Phase 2: imports run only after the queue drained.
        #expect(
            await sendEvent(
                fixture, .persistedLocally(fileType: .metrics),
                expect: .processingLocally(current: .metrics, total: 2)
            )
        )
        #expect(
            await sendEvent(
                fixture, .exportedToHealthKit(fileType: .metrics),
                expect: .exportingToHealthKit(current: .metrics, total: 2)
            )
        )

        // No completion before the last file is exported: the first export
        // must not complete the session.
        #expect(!fixture.stageValues.contains(.completed))

        #expect(
            await sendEvent(
                fixture, .persistedLocally(fileType: .activity),
                expect: .processingLocally(current: .activity, total: 2)
            )
        )
        #expect(await sendEvent(fixture, .exportedToHealthKit(fileType: .activity), expect: .completed))
    }

    @Test
    func midSyncUnchangedCountUpdateDoesNotResetProgress() async {
        let fixture = await makePipeline()

        #expect(await sendSyncState(fixture, .requestingFileList, expect: .requestingFiles))
        #expect(
            await sendSyncState(
                fixture, .fileListReceived(2), expect: .downloadingFiles(total: 2, current: nil, completed: 0)
            )
        )
        #expect(
            await sendEvent(
                fixture, .exportedToHealthKit(fileType: .activity),
                expect: .exportingToHealthKit(current: .activity, total: 2)
            )
        )
        // A mid-sync update repeats the same cumulative count: it emits
        // nothing. The final export then completes the session.
        fixture.syncState.yield(.fileListReceived(2))
        #expect(await sendEvent(fixture, .exportedToHealthKit(fileType: .weight), expect: .completed))

        #expect(await waitUntil { fixture.stageValues.last == .completed })
        let downloadingStages = fixture.stageValues.filter { stage in
            if case .downloadingFiles = stage { return true }
            return false
        }
        #expect(downloadingStages.count == 1)
    }

    @Test
    func paginationPageWithLargerCountStillCompletes() async {
        let fixture = await makePipeline()

        #expect(await sendSyncState(fixture, .requestingFileList, expect: .requestingFiles))
        #expect(
            await sendSyncState(
                fixture, .fileListReceived(2), expect: .downloadingFiles(total: 2, current: nil, completed: 0)
            )
        )
        #expect(
            await sendEvent(
                fixture, .exportedToHealthKit(fileType: .activity),
                expect: .exportingToHealthKit(current: .activity, total: 2)
            )
        )
        // A pagination page extends the cumulative total after an export.
        #expect(
            await sendSyncState(
                fixture, .fileListReceived(3),
                expect: .downloadingFiles(total: 3, current: nil, completed: 0)
            )
        )
        #expect(
            await sendEvent(
                fixture, .exportedToHealthKit(fileType: .weight),
                expect: .exportingToHealthKit(current: .weight, total: 3)
            )
        )
        #expect(await sendEvent(fixture, .exportedToHealthKit(fileType: .sleep), expect: .completed))
    }

    @Test
    func newFileDiscoveredMidSyncExtendsTotalAndCompletesAfterLastExport() async {
        let fixture = await makePipeline()

        #expect(await sendSyncState(fixture, .requestingFileList, expect: .requestingFiles))
        #expect(
            await sendSyncState(
                fixture, .fileListReceived(1), expect: .downloadingFiles(total: 1, current: nil, completed: 0)
            )
        )
        #expect(await sendEvent(fixture, .exportedToHealthKit(fileType: .activity), expect: .completed))
        // A newly discovered file arrives while the first export finished.
        #expect(
            await sendSyncState(
                fixture, .fileListReceived(2),
                expect: .downloadingFiles(total: 2, current: nil, completed: 0)
            )
        )
        #expect(await sendEvent(fixture, .exportedToHealthKit(fileType: .weight), expect: .completed))

        #expect(
            fixture.stageValues.contains(.downloadingFiles(total: 2, current: nil, completed: 0))
        )
    }

    @Test
    func emptyInitialListCompletesImmediately() async {
        let fixture = await makePipeline()

        #expect(await sendSyncState(fixture, .requestingFileList, expect: .requestingFiles))
        #expect(await sendSyncState(fixture, .fileListReceived(0), expect: .completed))

        #expect(!fixture.stageValues.contains { stage in
            if case .downloadingFiles = stage { return true }
            return false
        })
    }

    // MARK: - Failure latching

    @Test
    func failureLatchesTerminalStageAgainstLaterEvents() async {
        let fixture = await makePipeline()

        #expect(await sendSyncState(fixture, .requestingFileList, expect: .requestingFiles))
        #expect(
            await sendSyncState(
                fixture, .fileListReceived(2), expect: .downloadingFiles(total: 2, current: nil, completed: 0)
            )
        )
        #expect(
            await sendEvent(
                fixture,
                .failed(fileType: .activity, error: .fileProcessingFailed(fileType: .activity)),
                expect: .failed(.fileProcessingFailed(fileType: .activity))
            )
        )
        let stageCountAtFailure = fixture.stages.count

        // The failed session keeps delivering events; while the failure is
        // latched they emit nothing, so .failed stays the last stage and no
        // .completed overwrites it. The suppressed inputs cross three
        // streams, so their processing is awaited out.
        fixture.events.yield(.exportedToHealthKit(fileType: .activity))
        fixture.events.yield(.exportedToHealthKit(fileType: .weight))
        fixture.syncState.yield(.fileListReceived(2))
        fixture.downloadProgress.yield(
            DownloadProgress(fileType: .activity, bytesReceived: 50, totalBytes: 100)
        )
        await quiesce()

        #expect(fixture.stages.count == stageCountAtFailure)
        #expect(fixture.stageValues.last == .failed(.fileProcessingFailed(fileType: .activity)))
        #expect(!fixture.stageValues.contains(.completed))

        // A later failure in the same session neither re-emits nor replaces
        // the latched error: the first failure stays the visible one.
        fixture.events.yield(
            .failed(fileType: .weight, error: .connectionFailed(deviceName: nil))
        )
        await quiesce()
        #expect(fixture.stages.count == stageCountAtFailure)
        #expect(fixture.stageValues.last == .failed(.fileProcessingFailed(fileType: .activity)))
    }

    @Test
    func multipleFailedFileEventsEmitFailedStageOnce() async {
        let fixture = await makePipeline()

        #expect(await sendSyncState(fixture, .requestingFileList, expect: .requestingFiles))
        #expect(
            await sendSyncState(
                fixture, .fileListReceived(3), expect: .downloadingFiles(total: 3, current: nil, completed: 0)
            )
        )
        // Three files fail in one session: the terminal .failed stage must
        // be emitted exactly once, carrying the first failure. The events
        // stream is FIFO, so the three failures are processed in order.
        fixture.events.yield(
            .failed(fileType: .activity, error: .fileProcessingFailed(fileType: .activity))
        )
        fixture.events.yield(
            .failed(fileType: .weight, error: .fileProcessingFailed(fileType: .weight))
        )
        fixture.events.yield(
            .failed(fileType: .sleep, error: .fileProcessingFailed(fileType: .sleep))
        )
        await quiesce()

        let failedStages = fixture.stageValues.filter { stage in
            if case .failed = stage { return true }
            return false
        }
        #expect(failedStages.count == 1)
        #expect(fixture.stageValues.last == .failed(.fileProcessingFailed(fileType: .activity)))
    }

    @Test
    func syncStateFailureAlsoLatchesTerminalStage() async {
        let fixture = await makePipeline()

        #expect(await sendSyncState(fixture, .requestingFileList, expect: .requestingFiles))
        #expect(
            await sendSyncState(
                fixture, .fileListReceived(1), expect: .downloadingFiles(total: 1, current: nil, completed: 0)
            )
        )
        #expect(
            await sendSyncState(
                fixture, .failed(.connectionFailed(deviceName: "Watch")),
                expect: .failed(.connectionFailed(deviceName: "Watch"))
            )
        )
        // The latched failure suppresses the later processing event.
        fixture.events.yield(.exportedToHealthKit(fileType: .activity))
        await quiesce()

        #expect(fixture.stageValues.last == .failed(.connectionFailed(deviceName: "Watch")))
        #expect(!fixture.stageValues.contains(.completed))
    }

    @Test
    func newSessionAfterFailureCompletesNormally() async {
        let fixture = await makePipeline()

        #expect(await sendSyncState(fixture, .requestingFileList, expect: .requestingFiles))
        #expect(
            await sendSyncState(
                fixture, .fileListReceived(2), expect: .downloadingFiles(total: 2, current: nil, completed: 0)
            )
        )
        #expect(
            await sendEvent(
                fixture,
                .failed(fileType: .activity, error: .fileProcessingFailed(fileType: .activity)),
                expect: .failed(.fileProcessingFailed(fileType: .activity))
            )
        )
        // The failed session keeps delivering events; they must not complete
        // it. They share the events stream with the new session's export,
        // so the FIFO order keeps them ahead of it.
        fixture.events.yield(.exportedToHealthKit(fileType: .activity))
        fixture.events.yield(.exportedToHealthKit(fileType: .weight))
        await quiesce()

        // A new session starts clean and completes normally.
        #expect(await sendSyncState(fixture, .requestingFileList, expect: .requestingFiles))
        #expect(
            await sendSyncState(
                fixture, .fileListReceived(1),
                expect: .downloadingFiles(total: 1, current: nil, completed: 0)
            )
        )
        #expect(await sendEvent(fixture, .exportedToHealthKit(fileType: .activity), expect: .completed))

        #expect(fixture.stageValues.filter { $0 == .completed }.count == 1)
    }

    // MARK: - Commands

    @Test
    func stopSyncForwardsToRepositoryRequestStopSync() async {
        let fixture = await makePipeline()

        await fixture.pipeline.stopSync()

        #expect(fixture.repository.requestStopSyncVoidCallsCount == 1)
    }

    @Test
    func stoppedSessionEndsIdleAndSubsequentSessionCompletes() async {
        let fixture = await makePipeline()

        #expect(await sendSyncState(fixture, .requestingFileList, expect: .requestingFiles))
        #expect(
            await sendSyncState(
                fixture, .fileListReceived(2), expect: .downloadingFiles(total: 2, current: nil, completed: 0)
            )
        )

        // The stopped session drains into .idle: no .completed and no
        // latched .failed stage.
        #expect(await sendSyncState(fixture, .idle, expect: .idle))
        #expect(!fixture.stageValues.contains(.completed))
        #expect(!fixture.stageValues.contains { stage in
            if case .failed = stage { return true }
            return false
        })

        // A subsequent session starts clean and reaches .completed.
        #expect(await sendSyncState(fixture, .requestingFileList, expect: .requestingFiles))
        #expect(
            await sendSyncState(
                fixture, .fileListReceived(1),
                expect: .downloadingFiles(total: 1, current: nil, completed: 0)
            )
        )
        #expect(await sendEvent(fixture, .exportedToHealthKit(fileType: .activity), expect: .completed))
    }

    // MARK: - Drain

    @Test
    func emptyFailureDrainCompletesSync() async {
        let fixture = await makePipeline()

        #expect(await sendSyncState(fixture, .requestingFileList, expect: .requestingFiles))
        #expect(
            await sendSyncState(
                fixture, .fileListReceived(1), expect: .downloadingFiles(total: 1, current: nil, completed: 0)
            )
        )
        // The download queue drained with no failed files: the sync completes.
        #expect(await sendEvent(fixture, .allFilesProcessed, expect: .completed))
    }

    @Test
    func drainWithoutFailedFileSummaryCompletesSync() async {
        let fixture = await makePipeline()

        #expect(await sendSyncState(fixture, .requestingFileList, expect: .requestingFiles))
        #expect(
            await sendSyncState(
                fixture, .fileListReceived(2), expect: .downloadingFiles(total: 2, current: nil, completed: 0)
            )
        )
        // B1: Android has no failed-file summary — per-file failures are
        // log-only and the drain event carries no failure list, so the sync
        // completes instead of latching a failure stage.
        #expect(await sendEvent(fixture, .allFilesProcessed, expect: .completed))
        #expect(!fixture.stageValues.contains { stage in
            if case .failed = stage { return true }
            return false
        })

        // A repeated drain event does not emit a duplicate completion.
        let stageCountAtDrain = fixture.stages.count
        fixture.events.yield(.allFilesProcessed)
        await quiesce()
        #expect(fixture.stages.count == stageCountAtDrain)
    }

    @Test
    func drainAfterCompletedDoesNotDuplicateCompletion() async {
        let fixture = await makePipeline()

        #expect(await sendSyncState(fixture, .requestingFileList, expect: .requestingFiles))
        // An empty file list already completes the sync.
        #expect(await sendSyncState(fixture, .fileListReceived(0), expect: .completed))

        // The drain event for the empty list must not emit .completed again.
        fixture.events.yield(.allFilesProcessed)
        await quiesce()

        #expect(fixture.stageValues.filter { $0 == .completed }.count == 1)
    }

    // MARK: - Fixture

    private struct PipelineFixture {
        let pipeline: SyncPipelineUseCase
        let repository: GarminFileSyncRepositoryMock
        let syncState: TestStreamSource<GarminSyncState>
        let downloadProgress: TestStreamSource<DownloadProgress?>
        let events: TestStreamSource<FileProcessingEvent>
        let stages: StreamCollector<PipelineProgress>

        var stageValues: [PipelineStage] { stages.values.map(\.stage) }
    }

    private func makePipeline() async -> PipelineFixture {
        let repository = GarminFileSyncRepositoryMock()
        let syncState = TestStreamSource<GarminSyncState>()
        let downloadProgress = TestStreamSource<DownloadProgress?>()
        let events = TestStreamSource<FileProcessingEvent>()
        repository.underlyingSyncState = syncState.stream
        repository.underlyingDownloadProgress = downloadProgress.stream
        repository.underlyingFileProcessingEvents = events.stream
        let pipeline = SyncPipelineUseCase(fileSyncRepository: repository)
        // The pipeline subscribes to the repository's streams in its init
        // tasks; await the handshakes so no driven input is lost.
        #expect(await syncState.waitForSubscription())
        #expect(await downloadProgress.waitForSubscription())
        #expect(await events.waitForSubscription())
        let stages = StreamCollector<PipelineProgress>()
        _ = startCollecting(pipeline.progress, into: stages)
        // The progress stream replays its current value on subscription,
        // which also confirms the collector is subscribed.
        #expect(await waitUntil { stages.count >= 1 })
        return PipelineFixture(
            pipeline: pipeline,
            repository: repository,
            syncState: syncState,
            downloadProgress: downloadProgress,
            events: events,
            stages: stages
        )
    }

    private func currentStage(of pipeline: SyncPipelineUseCase) async -> PipelineStage? {
        guard let progress = await currentValue(of: pipeline.progress) else { return nil }
        return progress.stage
    }

    @discardableResult
    private func sendSyncState(
        _ fixture: PipelineFixture,
        _ state: GarminSyncState,
        expect stage: PipelineStage
    ) async -> Bool {
        fixture.syncState.yield(state)
        return await waitUntil { await currentStage(of: fixture.pipeline) == stage }
    }

    @discardableResult
    private func sendEvent(
        _ fixture: PipelineFixture,
        _ event: FileProcessingEvent,
        expect stage: PipelineStage
    ) async -> Bool {
        fixture.events.yield(event)
        return await waitUntil { await currentStage(of: fixture.pipeline) == stage }
    }

    /// The pipeline consumes the repository's three streams through
    /// independent tasks; inputs suppressed by a latched failure or an
    /// already-completed session emit nothing, so their processing can only
    /// be awaited out. 100 ms is a wide margin for an already-subscribed
    /// consumer.
    private func quiesce() async {
        try? await Task.sleep(for: .milliseconds(100))
    }
}
