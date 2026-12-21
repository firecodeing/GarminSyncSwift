import Combine
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct SyncPipelineTests {
    @Test
    func midSyncUnchangedCountUpdateDoesNotResetProgress() {
        let stub = StubGarminFileSyncRepository()
        let pipeline = SyncPipelineUseCase(fileSyncRepository: stub)
        var stages: [PipelineStage] = []
        let cancellable = pipeline.progress.sink { stages.append($0.stage) }

        stub.syncStateSubject.send(.requestingFileList)
        stub.syncStateSubject.send(.fileListReceived(2))
        stub.fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity"))
        // A mid-sync update repeats the same cumulative count.
        stub.syncStateSubject.send(.fileListReceived(2))
        stub.fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity 2"))

        #expect(stages.last == .completed)
        let downloadingStages = stages.filter { stage in
            if case .downloadingFiles = stage { return true }
            return false
        }
        #expect(downloadingStages.count == 1)
        cancellable.cancel()
    }

    @Test
    func paginationPageWithLargerCountStillCompletes() {
        let stub = StubGarminFileSyncRepository()
        let pipeline = SyncPipelineUseCase(fileSyncRepository: stub)
        var stages: [PipelineStage] = []
        let cancellable = pipeline.progress.sink { stages.append($0.stage) }

        stub.syncStateSubject.send(.requestingFileList)
        stub.syncStateSubject.send(.fileListReceived(2))
        stub.fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity"))
        // A pagination page extends the cumulative total after an export.
        stub.syncStateSubject.send(.fileListReceived(3))
        stub.fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity 2"))
        stub.fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity 3"))

        #expect(stages.last == .completed)
        cancellable.cancel()
    }

    @Test
    func newFileDiscoveredMidSyncExtendsTotalAndCompletesAfterLastExport() {
        let stub = StubGarminFileSyncRepository()
        let pipeline = SyncPipelineUseCase(fileSyncRepository: stub)
        var stages: [PipelineStage] = []
        let cancellable = pipeline.progress.sink { stages.append($0.stage) }

        stub.syncStateSubject.send(.requestingFileList)
        stub.syncStateSubject.send(.fileListReceived(1))
        stub.fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity"))
        // A newly discovered file arrives while the first export finished.
        stub.syncStateSubject.send(.fileListReceived(2))
        stub.fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity 2"))

        #expect(stages.contains(.downloadingFiles(total: 2)))
        #expect(stages.last == .completed)
        cancellable.cancel()
    }

    @Test
    func emptyInitialListCompletesImmediately() {
        let stub = StubGarminFileSyncRepository()
        let pipeline = SyncPipelineUseCase(fileSyncRepository: stub)
        var stages: [PipelineStage] = []
        let cancellable = pipeline.progress.sink { stages.append($0.stage) }

        stub.syncStateSubject.send(.requestingFileList)
        stub.syncStateSubject.send(.fileListReceived(0))

        #expect(stages.last == .completed)
        #expect(!stages.contains { stage in
            if case .downloadingFiles = stage { return true }
            return false
        })
        cancellable.cancel()
    }

    @Test
    func failureLatchesTerminalStageAgainstLaterEvents() {
        let stub = StubGarminFileSyncRepository()
        let pipeline = SyncPipelineUseCase(fileSyncRepository: stub)
        var stages: [PipelineStage] = []
        let cancellable = pipeline.progress.sink { stages.append($0.stage) }

        stub.syncStateSubject.send(.requestingFileList)
        stub.syncStateSubject.send(.fileListReceived(2))
        stub.fileProcessingEventsSubject.send(
            .failed(fileName: "Activity", error: .fileProcessingFailed(fileName: "Activity"))
        )
        let stageCountAtFailure = stages.count

        // The failed session keeps delivering events; while the failure is
        // latched they emit nothing, so .failed stays the last stage and no
        // .completed overwrites it.
        stub.fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity"))
        stub.fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity 2"))
        stub.syncStateSubject.send(.fileListReceived(2))
        stub.downloadProgressSubject.send(DownloadProgress(fileName: "Activity", bytesReceived: 50, totalBytes: 100))

        #expect(stages.count == stageCountAtFailure)
        #expect(stages.last == .failed(.fileProcessingFailed(fileName: "Activity")))
        #expect(!stages.contains(.completed))

        // A later failure in the same session neither re-emits nor replaces
        // the latched error: the first failure stays the visible one.
        stub.fileProcessingEventsSubject.send(
            .failed(fileName: "Activity 2", error: .connectionFailed(deviceName: nil))
        )
        #expect(stages.count == stageCountAtFailure)
        #expect(stages.last == .failed(.fileProcessingFailed(fileName: "Activity")))
        cancellable.cancel()
    }

    @Test
    func multipleFailedFileEventsEmitFailedStageOnce() {
        let stub = StubGarminFileSyncRepository()
        let pipeline = SyncPipeline(fileSyncRepository: stub)
        var stages: [PipelineStage] = []
        let cancellable = pipeline.progress.sink { stages.append($0.stage) }

        stub.syncStateSubject.send(.requestingFileList)
        stub.syncStateSubject.send(.fileListReceived(3))
        // Three files fail in one session: the terminal .failed stage must
        // be emitted exactly once, carrying the first failure.
        stub.fileProcessingEventsSubject.send(
            .failed(fileName: "Activity", error: .fileProcessingFailed(fileName: "Activity"))
        )
        stub.fileProcessingEventsSubject.send(
            .failed(fileName: "Activity 2", error: .fileProcessingFailed(fileName: "Activity 2"))
        )
        stub.fileProcessingEventsSubject.send(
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
        let stub = StubGarminFileSyncRepository()
        let pipeline = SyncPipelineUseCase(fileSyncRepository: stub)
        var stages: [PipelineStage] = []
        let cancellable = pipeline.progress.sink { stages.append($0.stage) }

        stub.syncStateSubject.send(.requestingFileList)
        stub.syncStateSubject.send(.fileListReceived(1))
        stub.syncStateSubject.send(.failed(.connectionFailed(deviceName: "Watch")))
        stub.fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity"))

        #expect(stages.last == .failed(.connectionFailed(deviceName: "Watch")))
        #expect(!stages.contains(.completed))
        cancellable.cancel()
    }

    @Test
    func newSessionAfterFailureCompletesNormally() {
        let stub = StubGarminFileSyncRepository()
        let pipeline = SyncPipelineUseCase(fileSyncRepository: stub)
        var stages: [PipelineStage] = []
        let cancellable = pipeline.progress.sink { stages.append($0.stage) }

        stub.syncStateSubject.send(.requestingFileList)
        stub.syncStateSubject.send(.fileListReceived(2))
        stub.fileProcessingEventsSubject.send(
            .failed(fileName: "Activity", error: .fileProcessingFailed(fileName: "Activity"))
        )
        // The failed session keeps delivering events; they must not complete it.
        stub.fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity"))
        stub.fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity 2"))

        // A new session starts clean and completes normally.
        stub.syncStateSubject.send(.requestingFileList)
        stub.syncStateSubject.send(.fileListReceived(1))
        stub.fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: "Activity"))

        #expect(stages.last == .completed)
        #expect(stages.filter { $0 == .completed }.count == 1)
        cancellable.cancel()
    }
}
