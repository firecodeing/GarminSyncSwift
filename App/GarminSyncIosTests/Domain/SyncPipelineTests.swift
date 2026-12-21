/*  Copyright (C) 2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios (GNU Affero General Public License
 version 3). */

import Combine
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct SyncPipelineTests {
    @Test
    func midSyncUnchangedCountUpdateDoesNotResetProgress() {
        let stub = StubGarminFileSyncRepository()
        let pipeline = SyncPipeline(fileSyncRepository: stub)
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
        let pipeline = SyncPipeline(fileSyncRepository: stub)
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
        let pipeline = SyncPipeline(fileSyncRepository: stub)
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
        let pipeline = SyncPipeline(fileSyncRepository: stub)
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
}
