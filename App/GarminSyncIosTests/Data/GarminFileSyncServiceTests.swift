import Combine
import Foundation
import GarminProtobuf
import Testing
@testable import GarminCore
@testable import GarminSyncIos

private enum TestError: Error {
    case testError
}

@MainActor
struct GarminFileSyncServiceTests {
    // MARK: - Basic behavior

    @Test
    func requestFileListDoesNotCrashWithoutCommunicator() {
        let repository = BLEGarminRepository(createCentral: false)
        let service = GarminFileSyncService(bleRepository: repository)

        service.requestFileList()

        #expect(service.syncStateSubject.value == .idle)
    }

    @Test
    func resetClearsState() {
        let repository = BLEGarminRepository(createCentral: false)
        let service = GarminFileSyncService(bleRepository: repository)
        service.requestFileList()

        service.reset()

        #expect(service.syncStateSubject.value == .idle)
        #expect(service.discoveredFilesSubject.value.isEmpty)
        #expect(service.downloadProgressSubject.value == nil)
    }

    @Test
    func requestFileListTriggersHealthKitAuthOnce() async {
        let repository = BLEGarminRepository(createCentral: false)
        let healthKit = HealthKitRepositoryMock()
        let service = GarminFileSyncService(bleRepository: repository)
        service.healthKitRepository = healthKit

        service.requestFileList()
        service.requestFileList()

        try? await Task.sleep(nanoseconds: 100_000_000)

        #expect(healthKit.requestAuthorizationVoidCallsCount == 1)
    }

    @Test
    func handleGFIDPacketIgnoresInvalidPackets() {
        let repository = BLEGarminRepository(createCentral: false)
        let service = GarminFileSyncService(bleRepository: repository)

        service.handleGFIDPacket([0x00, 0x01, 0x02])

        #expect(service.syncStateSubject.value == .idle)
    }

    // MARK: - File list collection

    @Test
    func itemListRequestsFilesOneAtATime() throws {
        let fixture = SyncFixture()

        let items = [
            itemWithUidAndType(uidMost: 101, typeName: "fit_type_4"),
            itemWithUidAndType(uidMost: 102, typeName: "fit_type_4"),
            itemWithUidAndType(uidMost: 103, typeName: "fit_type_4"),
        ]
        fixture.service.handleGFIDPacket(try itemListPacket(items: items))

        // Exactly one pull request goes out, for the first item: the watch
        // rejects batches of simultaneous pull requests, so files must be
        // requested one at a time. A batch implementation requests all three.
        #expect(pullRequestUids(fixture.transport) == [101])
    }

    @Test
    func awaitingTransferWithoutPendingItemIsRetriedWhenItemArrives() throws {
        let fixture = SyncFixture()

        // A transfer handle arrives while no pull item is outstanding.
        fixture.service.handleGFIDPacket(try pullItemResponsePacket(result: .success, transferHandle: 103))
        #expect(fixture.service.transferHandleToItem[103] == nil)

        // A newly discovered file arrives; the pending transfer pairs with it.
        let discoveredItem = itemWithUidAndType(uidMost: 103, typeName: "fit_type_4")
        fixture.service.handleGFIDPacket(try itemListPacket(items: [discoveredItem]))

        #expect(fixture.service.transferHandleToItem[103]?.uid == discoveredItem.uid)
    }

    @Test
    func discoveredFilesPublisherEmits() {
        let repository = BLEGarminRepository(createCentral: false)
        let service = GarminFileSyncService(bleRepository: repository)
        var received: [GarminSyncFile] = []
        var cancellable: AnyCancellable?
        cancellable = service.discoveredFiles.sink { files in
            received = files
        }

        service.discoveredFilesSubject.send([GarminSyncFile(name: "test")])

        #expect(received.count == 1)
        #expect(received.first?.name == "test")
        cancellable?.cancel()
    }

    @Test
    func itemListResponseSendsPullableFileCount() throws {
        let fixture = SyncFixture()
        let items = mixedPullableItems()

        fixture.service.handleGFIDPacket(try itemListPacket(items: items))

        #expect(items.count == 8)
        #expect(fixture.service.syncStateSubject.value == .fileListReceived(3))
    }

    @Test
    func discoveredFilesContainsOnlyPullableItems() throws {
        let fixture = SyncFixture()
        let items = mixedPullableItems()

        fixture.service.handleGFIDPacket(try itemListPacket(items: items))

        // Only the three pullable items are listed (activity, weight, and
        // the weight entry resolved through the response name map);
        // non-pullable items such as workouts, settings, and unknown types
        // are hidden, and every listed file has a resolvable name.
        let names = fixture.service.discoveredFilesSubject.value.map(\.name)
        #expect(names.count == 3)
        #expect(!names.contains("Unknown item"))
    }

    @Test
    func pullableFileCountAccumulatesAcrossItemListPages() throws {
        let fixture = SyncFixture()
        var states: [GarminSyncState] = []
        let cancellable = fixture.service.syncState.sink { states.append($0) }

        fixture.service.handleGFIDPacket(try itemListPacket(items: [
            itemWithGdxmlString("fit_type_4"),
            itemWithGdxmlString("fit_type_5"),
        ]))
        fixture.service.handleGFIDPacket(try itemListPacket(items: [
            itemWithGdxmlString("fit_type_68"),
        ]))

        #expect(states.contains(.fileListReceived(1)))
        #expect(fixture.service.syncStateSubject.value == .fileListReceived(2))
        #expect(fixture.service.discoveredFilesSubject.value.count == 2)
        cancellable.cancel()
    }

    @Test
    func itemAddedNotificationSendsPullableFileCount() throws {
        let fixture = SyncFixture()

        fixture.service.handleGFIDPacket(try itemAddedPacket(items: [
            itemWithGdxmlString("fit_type_68"),
            itemWithGdxmlString("fit_type_5"),
        ]))

        #expect(fixture.service.syncStateSubject.value == .fileListReceived(1))
        #expect(fixture.service.discoveredFilesSubject.value.count == 1)
    }

    @Test
    func resetSyncedFlagsClearsSyncedFlagOnEveryListedItem() throws {
        let fixture = SyncFixture()

        let firstItem = itemWithUidAndType(uidMost: 101, typeName: "fit_type_4")
        let secondItem = itemWithUidAndType(uidMost: 102, typeName: "fit_type_32")

        fixture.service.resetSyncedFlags()

        // The reset lists every item, including ones already marked
        // synced: the list request must not exclude the synced flag.
        let listRequests = writtenSmartMessages(fixture.transport).filter {
            $0.fileAccessService.hasItemListRequest
        }
        #expect(listRequests.count == 1)
        #expect(listRequests.first?.fileAccessService.itemListRequest.excludeAllFlags.isEmpty == true)

        // The listed items get their synced flag cleared instead of being
        // queued for download.
        fixture.service.handleGFIDPacket(try itemListPacket(items: [firstItem, secondItem]))

        let flagClears = writtenSmartMessages(fixture.transport).filter {
            $0.fileAccessService.hasModifyFlagsRequest
        }
        #expect(
            flagClears.map { $0.fileAccessService.modifyFlagsRequest.uid.mostSignificant } == [101, 102]
        )
        for request in flagClears.map(\.fileAccessService.modifyFlagsRequest) {
            #expect(request.clearFlags_p.map { $0.mostSignificant } == [FileSyncServiceHandler.flagsSynced])
            #expect(request.setFlags.isEmpty)
        }
        #expect(pullRequestUids(fixture.transport).isEmpty)
    }

    @Test
    func requestFileListIsSuppressedDuringSyncedFlagsReset() {
        let fixture = SyncFixture()

        fixture.service.resetSyncedFlags()
        fixture.transport.writeDataUInt8VoidReceivedInvocations.removeAll()

        // A sync started while the reset lists the watch items must not
        // open a second, concurrent item list session: both would share
        // the handler's pagination state.
        fixture.service.requestFileList()

        #expect(
            writtenSmartMessages(fixture.transport).filter {
                $0.fileAccessService.hasItemListRequest
            }.isEmpty
        )
        #expect(batteryStatusSmartCount(fixture.transport) == 0)
        #expect(fixture.service.syncStateSubject.value == .idle)
    }

    @Test
    func resetSyncedFlagsIsSuppressedDuringParkedSyncStart() {
        let fixture = SyncFixture(registerGFDI: false)

        // The sync start is parked until the GFDI service is registered;
        // a reset must not start while that start is pending.
        fixture.service.requestFileList()
        fixture.service.resetSyncedFlags()

        #expect(writtenEnvelopes(fixture.transport).isEmpty)
    }

    // MARK: - Download processing (B1/B2, FLAG-9, A5)

    @Test
    func failedDownloadResultSkipsItemWithoutEventOrMarkSynced() async {
        let fixture = SyncFixture()
        let handle: UInt32 = 42
        fixture.service.transferHandleToItem[handle] = itemWithUidAndType(uidMost: 101, typeName: "fit_type_4")

        var events: [FileProcessingEvent] = []
        let cancellable = fixture.service.fileProcessingEvents.sink { events.append($0) }

        await fixture.service.processDownloadedFile(
            result: FileV2DownloadedData(transferHandle: handle, data: [0x00, 0x01], success: false),
            handle: handle
        )

        // B1: a failed transfer skips the item on first failure — log only,
        // no retry, no event, and no mark-synced request reaches the watch.
        #expect(events.isEmpty)
        #expect(modifyFlagsRequests(fixture.transport).isEmpty)
        cancellable.cancel()
    }

    @Test
    func emptyDownloadDataSkipsItemWithoutEventOrMarkSynced() async {
        let fixture = SyncFixture()
        let handle: UInt32 = 42
        fixture.service.transferHandleToItem[handle] = itemWithUidAndType(uidMost: 101, typeName: "fit_type_4")

        var events: [FileProcessingEvent] = []
        let cancellable = fixture.service.fileProcessingEvents.sink { events.append($0) }

        await fixture.service.processDownloadedFile(
            result: FileV2DownloadedData(transferHandle: handle, data: [], success: true),
            handle: handle
        )

        #expect(events.isEmpty)
        #expect(modifyFlagsRequests(fixture.transport).isEmpty)
        cancellable.cancel()
    }

    @Test
    func unidentifiableItemIsDroppedWithoutEvent() async {
        let fixture = SyncFixture()

        var events: [FileProcessingEvent] = []
        let cancellable = fixture.service.fileProcessingEvents.sink { events.append($0) }

        // No transferHandleToItem entry: without an identifiable item there
        // is nothing to record.
        await fixture.service.processDownloadedFile(
            result: FileV2DownloadedData(transferHandle: 99, data: [0x00], success: true),
            handle: 99
        )

        #expect(events.isEmpty)
        cancellable.cancel()
    }

    @Test
    func parseFailureLeavesItemUnsyncedWithoutCompletionEvent() async {
        let fixture = SyncFixture()
        seedFileListPhase(fixture.service)
        let handle: UInt32 = 42
        fixture.service.transferHandleToItem[handle] = itemWithUidAndType(uidMost: 101, typeName: "fit_type_4")

        var events: [FileProcessingEvent] = []
        let cancellable = fixture.service.fileProcessingEvents.sink { events.append($0) }

        await fixture.service.processDownloadedFile(
            result: FileV2DownloadedData(transferHandle: handle, data: [0x00, 0x01, 0x02, 0x03], success: true),
            handle: handle
        )

        // The download event was emitted, but the parse failure is log-only:
        // no completion event and no mark-synced request. The import phase
        // still ran to the end of the session.
        await waitUntil { containsAllFilesProcessedEvent(events) }
        #expect(events.contains { event in
            if case .downloaded = event { return true }
            return false
        })
        #expect(!containsCompletionEvent(events))
        #expect(modifyFlagsRequests(fixture.transport).isEmpty)
        cancellable.cancel()
    }

    @Test
    func successfulDownloadMarksItemSyncedAndEmitsCompletionEvent() async {
        let fixture = SyncFixture()
        seedFileListPhase(fixture.service)
        let handle: UInt32 = 42
        fixture.service.transferHandleToItem[handle] = itemWithUidAndType(uidMost: 101, typeName: "fit_type_32")

        var events: [FileProcessingEvent] = []
        let cancellable = fixture.service.fileProcessingEvents.sink { events.append($0) }

        await fixture.service.processDownloadedFile(
            result: FileV2DownloadedData(transferHandle: handle, data: Self.monitoringFitFile, success: true),
            handle: handle
        )

        // B2: the download phase records the file; the import phase marks it
        // synced after the successful import, and the file counts as
        // processed.
        await waitUntil { modifyFlagsRequests(fixture.transport).count == 1 }
        let flags = modifyFlagsRequests(fixture.transport)
        #expect(flags.count == 1)
        #expect(flags.first?.setFlags.map { $0.mostSignificant } == [FileSyncServiceHandler.flagsSynced])
        #expect(flags.first?.clearFlags_p.isEmpty == true)
        #expect(containsCompletionEvent(events))
        cancellable.cancel()
    }

    @Test
    func healthKitExportFailureStillMarksItemSyncedAndCompletesFile() async {
        let fixture = SyncFixture()
        let healthKit = HealthKitRepositoryMock()
        healthKit.failActivitySampleExport()
        fixture.service.healthKitRepository = healthKit
        seedFileListPhase(fixture.service)
        let handle: UInt32 = 42
        fixture.service.transferHandleToItem[handle] = itemWithUidAndType(uidMost: 101, typeName: "fit_type_32")

        var events: [FileProcessingEvent] = []
        let cancellable = fixture.service.fileProcessingEvents.sink { events.append($0) }

        await fixture.service.processDownloadedFile(
            result: FileV2DownloadedData(transferHandle: handle, data: Self.monitoringFitFile, success: true),
            handle: handle
        )

        // B2: HealthKit export is best-effort — the item is already marked
        // synced and the file still counts as processed.
        await waitUntil { modifyFlagsRequests(fixture.transport).count == 1 }
        #expect(modifyFlagsRequests(fixture.transport).count == 1)
        #expect(containsCompletionEvent(events))
        #expect(!containsFailedEvent(events))
        cancellable.cancel()
    }

    @Test
    func healthKitExportFailureForHrvStillCompletesFile() async {
        let healthKit = HealthKitRepositoryMock()
        healthKit.exportHrvSampleSampleExportedHrvSampleVoidThrowableError = TestError.testError
        let events = await downloadAndCollectEvents(
            named: "fit_type_68",
            data: Self.hrvFitFile,
            healthKit: healthKit
        )

        #expect(containsCompletionEvent(events))
        #expect(!containsFailedEvent(events))
    }

    @Test
    func healthKitExportFailureForWeightStillCompletesFile() async {
        let healthKit = HealthKitRepositoryMock()
        healthKit.exportWeightSampleSampleExportedWeightSampleVoidThrowableError = TestError.testError
        let events = await downloadAndCollectEvents(
            named: "fit_type_9",
            data: Self.weightFitFile,
            healthKit: healthKit
        )

        #expect(containsCompletionEvent(events))
        #expect(!containsFailedEvent(events))
    }

    @Test
    func persistSuccessEmitsPersistedLocallyAndCompletesFile() async {
        // handleGFIDPacket elaborates packets only with a communicator, so
        // the seeding needs the full fixture.
        let fixture = SyncFixture()
        let persistence = GarminSyncPersistenceRepositoryMock()
        fixture.service.syncPersistenceService = persistence
        seedFileListPhase(fixture.service)
        let handle: UInt32 = 42
        fixture.service.transferHandleToItem[handle] = itemWithUidAndType(uidMost: 101, typeName: "fit_type_32")

        var events: [FileProcessingEvent] = []
        let cancellable = fixture.service.fileProcessingEvents.sink { events.append($0) }

        await fixture.service.processDownloadedFile(
            result: FileV2DownloadedData(transferHandle: handle, data: Self.monitoringFitFile, success: true),
            handle: handle
        )
        await waitUntil {
            persistence.persistResultFitParseResultDeviceIdStringDeviceNameStringVoidCallsCount == 1
        }
        #expect(persistence.persistResultFitParseResultDeviceIdStringDeviceNameStringVoidCallsCount == 1)
        #expect(events.contains { event in
            if case .persistedLocally = event { return true }
            return false
        })
        #expect(containsCompletionEvent(events))
        cancellable.cancel()
    }

    @Test
    func persistFailureEmitsTransientAlertAndLeavesItemUnsynced() async {
        let fixture = SyncFixture()
        let persistence = GarminSyncPersistenceRepositoryMock()
        persistence.persistResultFitParseResultDeviceIdStringDeviceNameStringVoidThrowableError = TestError.testError
        fixture.service.syncPersistenceService = persistence
        let alertUseCase = PresentTransientAlertUseCaseProtocolMock()
        fixture.service.presentTransientAlertUseCase = alertUseCase
        seedFileListPhase(fixture.service)
        let handle: UInt32 = 42
        fixture.service.transferHandleToItem[handle] = itemWithUidAndType(uidMost: 101, typeName: "fit_type_32")

        var events: [FileProcessingEvent] = []
        let cancellable = fixture.service.fileProcessingEvents.sink { events.append($0) }

        await fixture.service.processDownloadedFile(
            result: FileV2DownloadedData(transferHandle: handle, data: Self.monitoringFitFile, success: true),
            handle: handle
        )

        // FLAG-9: the persist section failed — the transient alert is
        // emitted and the item is NOT marked synced, so it is pulled again
        // on the next sync.
        await waitUntil { alertUseCase.executeTitleStringMessageStringVoidCallsCount == 1 }
        #expect(alertUseCase.executeTitleStringMessageStringVoidCallsCount == 1)
        #expect(alertUseCase.executeTitleStringMessageStringVoidReceivedArguments?.title == "Sync Error")
        #expect(
            alertUseCase.executeTitleStringMessageStringVoidReceivedArguments?.message.contains("Monitor") == true
        )
        #expect(modifyFlagsRequests(fixture.transport).isEmpty)
        #expect(!containsCompletionEvent(events))
        #expect(!events.contains { event in
            if case .persistedLocally = event { return true }
            return false
        })
        cancellable.cancel()
    }

    @Test
    func nonFitDownloadIsExportedToDirectoryAndMarkedSynced() async throws {
        let fixture = SyncFixture()
        let exportRepository = GarminFileExportRepositoryMock()
        fixture.service.fileExportRepository = exportRepository
        seedFileListPhase(fixture.service)
        let handle: UInt32 = 42
        fixture.service.transferHandleToItem[handle] = itemWithUidAndType(uidMost: 1, typeName: "DEVICE_XML")

        var events: [FileProcessingEvent] = []
        let cancellable = fixture.service.fileProcessingEvents.sink { events.append($0) }

        // XML content sniffs to the "xml" extension; the item has no modified
        // time and a uid whose upper 32 bits are zero, so no file date.
        let xmlData: [UInt8] = [0x3C, 0x3F, 0x78, 0x6D, 0x6C, 0x20, 0x76, 0x65, 0x72, 0x73, 0x69, 0x6F, 0x6E]
        await fixture.service.processDownloadedFile(
            result: FileV2DownloadedData(transferHandle: handle, data: xmlData, success: true),
            handle: handle
        )

        // A5: the non-FIT download is written to the export directory with
        // the Gadgetbridge naming, then marked synced (B2).
        await waitUntil {
            exportRepository
                .exportDownloadDataUInt8TypeNameStringFileDateDateUidSuffixStringFileExtensionStringVoidCallsCount == 1
        }
        #expect(exportRepository
            .exportDownloadDataUInt8TypeNameStringFileDateDateUidSuffixStringFileExtensionStringVoidCallsCount == 1)
        let arguments = try #require(
            exportRepository
                .exportDownloadDataUInt8TypeNameStringFileDateDateUidSuffixStringFileExtensionStringVoidReceivedArguments
        )
        #expect(arguments.data == xmlData)
        #expect(arguments.typeName == "DEVICE_XML")
        #expect(arguments.fileDate == nil)
        #expect(arguments.uidSuffix == "00000000-0000-0001-0000-000000000001")
        #expect(arguments.fileExtension == "xml")
        #expect(modifyFlagsRequests(fixture.transport).count == 1)
        #expect(containsCompletionEvent(events))
        cancellable.cancel()
    }

    @Test
    func exportWriteFailureLeavesItemUnsynced() async {
        let fixture = SyncFixture()
        let exportRepository = GarminFileExportRepositoryMock()
        exportRepository
            .exportDownloadDataUInt8TypeNameStringFileDateDateUidSuffixStringFileExtensionStringVoidThrowableError =
            TestError.testError
        fixture.service.fileExportRepository = exportRepository
        let handle: UInt32 = 42
        fixture.service.transferHandleToItem[handle] = itemWithUidAndType(uidMost: 1, typeName: "DEVICE_XML")

        var events: [FileProcessingEvent] = []
        let cancellable = fixture.service.fileProcessingEvents.sink { events.append($0) }

        let xmlData: [UInt8] = [0x3C, 0x3F, 0x78, 0x6D, 0x6C]
        await fixture.service.processDownloadedFile(
            result: FileV2DownloadedData(transferHandle: handle, data: xmlData, success: true),
            handle: handle
        )

        // The export-write failure is log-only: no mark-synced, no
        // completion event.
        #expect(modifyFlagsRequests(fixture.transport).isEmpty)
        #expect(!containsCompletionEvent(events))
        cancellable.cancel()
    }

    // MARK: - Sync flow (B1, FLAG-7, M4)

    @Test
    func failedPullSkipsItemOnFirstFailureAndRequestsNext() throws {
        let fixture = SyncFixture()

        var events: [FileProcessingEvent] = []
        let cancellable = fixture.service.fileProcessingEvents.sink { events.append($0) }

        let failedItem = itemWithUidAndType(uidMost: 101, typeName: "fit_type_4")
        let pulledItem = itemWithUidAndType(uidMost: 102, typeName: "fit_type_32")

        // The watch lists two pullable files; only the first pull request
        // goes out (files are requested one at a time).
        fixture.service.handleGFIDPacket(try itemListPacket(items: [failedItem, pulledItem]))
        #expect(pullRequestUids(fixture.transport) == [101])

        // B1: a rejected pull-item request skips the item on first failure —
        // no retry — and the next item is requested instead.
        fixture.service.handleGFIDPacket(try pullItemResponsePacket(result: .noAvailableResources))
        #expect(pullRequestUids(fixture.transport) == [101, 102])
        #expect(fixture.service.transferHandleToItem.isEmpty)
        #expect(!containsFailedEvent(events))
        cancellable.cancel()
    }

    @Test
    func failedPullOfLastItemDrainsWithSyncCompleteAndAllFilesProcessed() async throws {
        let fixture = SyncFixture()

        var events: [FileProcessingEvent] = []
        let cancellable = fixture.service.fileProcessingEvents.sink { events.append($0) }

        let failedItem = itemWithUidAndType(uidMost: 101, typeName: "fit_type_4")
        fixture.service.handleGFIDPacket(try itemListPacket(items: [failedItem]))

        // The single pull fails: the item is skipped (B1, no retry) and the
        // queue drains — the watch is told sync-complete and the pipeline
        // completion event fires (M4). The empty import phase runs its
        // completion sequence in its own task.
        fixture.service.handleGFIDPacket(try pullItemResponsePacket(result: .noAvailableResources))
        await waitUntil { containsAllFilesProcessedEvent(events) }

        #expect(pullRequestUids(fixture.transport) == [101])
        #expect(systemEvents(fixture.transport).contains(.syncComplete))
        #expect(containsAllFilesProcessedEvent(events))
        cancellable.cancel()
    }

    @Test
    func newSyncSessionRequestsFilesFreshAfterFailedPull() throws {
        let fixture = SyncFixture()

        let failedItem = itemWithUidAndType(uidMost: 101, typeName: "fit_type_4")

        // Session 1: the pull fails and the item is skipped.
        fixture.service.handleGFIDPacket(try itemListPacket(items: [failedItem]))
        fixture.service.handleGFIDPacket(try pullItemResponsePacket(result: .noAvailableResources))
        #expect(pullRequestUids(fixture.transport) == [101])

        // Session 2: a new sync starts; the file is requested fresh.
        fixture.service.requestFileList()
        fixture.service.handleGFIDPacket(try itemListPacket(items: [failedItem]))

        #expect(pullRequestUids(fixture.transport) == [101, 101])
        #expect(fixture.service.syncStateSubject.value == .fileListReceived(1))
    }

    @Test
    func queueAdvancesOnlyAtIncomingPackets() async throws {
        let fixture = SyncFixture()

        let firstItem = itemWithUidAndType(uidMost: 101, typeName: "fit_type_32")
        let secondItem = itemWithUidAndType(uidMost: 102, typeName: "fit_type_32")
        fixture.service.handleGFIDPacket(try itemListPacket(items: [firstItem, secondItem]))
        #expect(pullRequestUids(fixture.transport) == [101])

        fixture.service.handleGFIDPacket(try pullItemResponsePacket(result: .success, transferHandle: 201))
        #expect(fixture.service.transferHandleToItem[201]?.uid == firstItem.uid)

        await fixture.service.processDownloadedFile(
            result: FileV2DownloadedData(transferHandle: 201, data: Self.monitoringFitFile, success: true),
            handle: 201
        )

        // FLAG-7: the transfer-completion callback does not advance the
        // queue — the next pull request goes out only at the next incoming
        // GFDI packet.
        #expect(pullRequestUids(fixture.transport) == [101])

        fixture.service.handleGFIDPacket(try itemAddedPacket(items: []))
        #expect(pullRequestUids(fixture.transport) == [101, 102])
    }

    @Test
    func drainAfterSuccessfulDownloadEmitsSyncCompleteAndAllFilesProcessed() async throws {
        let fixture = SyncFixture()

        var events: [FileProcessingEvent] = []
        let cancellable = fixture.service.fileProcessingEvents.sink { events.append($0) }

        let item = itemWithUidAndType(uidMost: 101, typeName: "fit_type_32")
        fixture.service.handleGFIDPacket(try itemListPacket(items: [item]))
        fixture.service.handleGFIDPacket(try pullItemResponsePacket(result: .success, transferHandle: 201))
        #expect(fixture.service.transferHandleToItem[201]?.uid == item.uid)

        await fixture.service.processDownloadedFile(
            result: FileV2DownloadedData(transferHandle: 201, data: Self.monitoringFitFile, success: true),
            handle: 201
        )
        // Phase 1 records the download only: no mark-synced and no
        // completion before the drain.
        #expect(modifyFlagsRequests(fixture.transport).isEmpty)
        #expect(!containsAllFilesProcessedEvent(events))

        // The next incoming packet runs the drain check: the queue is empty,
        // the import phase marks the file synced, and the watch is told
        // sync-complete before the pipeline completes (M4).
        fixture.service.handleGFIDPacket(try itemAddedPacket(items: []))
        await waitUntil { containsAllFilesProcessedEvent(events) }

        #expect(systemEvents(fixture.transport).contains(.syncComplete))
        #expect(modifyFlagsRequests(fixture.transport).count == 1)
        #expect(containsAllFilesProcessedEvent(events))
        cancellable.cancel()
    }

    // MARK: - Sync start sequences (M2, M3, M5, B4, AC-1, M6.1)

    @Test
    func defaultSyncStartRequestsV2FileListDirectly() {
        let fixture = SyncFixture()

        fixture.service.requestFileList()

        // The phone button requests the battery status, then the V2 file
        // list request goes out directly; the legacy filter sequence is not
        // implemented (Gadgetbridge #6700: some firmwares freeze on it).
        #expect(batteryStatusSmartCount(fixture.transport) == 1)
        #expect(
            writtenSmartMessages(fixture.transport).contains { smart in
                smart.fileAccessService.hasItemListRequest
            }
        )
        #expect(filterTypes(fixture.transport).isEmpty)
        #expect(fixture.service.syncStateSubject.value == .requestingFileList)
    }

    @Test
    func watchButtonStartSendsNoBatteryRequest() throws {
        let fixture = SyncFixture()

        // The watch sync button maps to Android's onFetchRecordedData(TYPE_ALL):
        // start with NO battery status request (M5), directly with the V2
        // file list (the legacy filter sequence is not implemented).
        fixture.service.handleGFIDPacket(try syncButtonPacket())

        #expect(
            writtenSmartMessages(fixture.transport).contains { smart in
                smart.fileAccessService.hasItemListRequest
            }
        )
        #expect(filterTypes(fixture.transport).isEmpty)
        #expect(
            !writtenSmartMessages(fixture.transport).contains { smart in
                smart.deviceStatusService.hasRemoteDeviceBatteryStatusRequest
            }
        )
        #expect(fixture.service.syncStateSubject.value == .requestingFileList)
    }

    @Test
    func gFDIReadySendsNoInitializationBurst() {
        let fixture = SyncFixture(registerGFDI: false)

        registerGFDIHandle(fixture.communicator)

        // The GFDI-ready hook sends no init messages: the Android
        // completeInitialization burst correlates with the file list request
        // going unanswered on the test watch.
        #expect(supportedFileTypesRequestCount(fixture.transport) == 0)
        #expect(!systemEvents(fixture.transport).contains(.syncReady))
        #expect(batteryStatusSmartCount(fixture.transport) == 0)
        #expect(writtenEnvelopes(fixture.transport).isEmpty)
    }

    @Test
    func parkedPhoneButtonStartRunsOnGFDIReady() {
        let fixture = SyncFixture(registerGFDI: false)

        // The sync button pressed before the GFDI service is registered:
        // the start is parked and nothing is sent (M3).
        fixture.service.requestFileList()
        #expect(writtenEnvelopes(fixture.transport).isEmpty)
        #expect(fixture.service.syncStateSubject.value == .idle)

        // Once the GFDI service is registered, the initialization runs and
        // the parked start follows it.
        registerGFDIHandle(fixture.communicator)

        #expect(supportedFileTypesRequestCount(fixture.transport) == 0)
        #expect(!systemEvents(fixture.transport).contains(.syncReady))
        #expect(batteryStatusSmartCount(fixture.transport) == 1) // parked start only
        #expect(
            writtenSmartMessages(fixture.transport).contains { smart in
                smart.fileAccessService.hasItemListRequest
            }
        )
        #expect(filterTypes(fixture.transport).isEmpty)
        #expect(fixture.service.syncStateSubject.value == .requestingFileList)
    }

    @Test
    func deviceInformationReplyCarriesInjectedIdentity() throws {
        let fixture = SyncFixture()
        fixture.service.deviceInformationIdentity = (
            bluetoothName: "TestPhone", manufacturer: "TestMaker", device: "TestModel"
        )

        // M1: the device-information reply carries the real identity.
        fixture.service.handleGFIDPacket(try deviceInformationPacket(maxPacketSize: 515))

        #expect(
            deviceInformationReplies(fixture.transport).contains { reply in
                reply.bluetoothName == "TestPhone" && reply.manufacturer == "TestMaker" && reply.device == "TestModel"
            }
        )
    }

    @Test
    func deviceInformationMaxPacketSizeIsForwardedToProtobufHandler() throws {
        let fixture = SyncFixture()

        // M6.1 / FLAG-2: the advertised max packet size is forwarded
        // unconditionally; 23 yields a max chunk size of 3.
        fixture.service.handleGFIDPacket(try deviceInformationPacket(maxPacketSize: 23))
        fixture.transport.writeDataUInt8VoidReceivedInvocations.removeAll()

        fixture.service.requestFileList()

        // The battery status Smart serializes to 5 bytes, larger than the
        // forwarded chunk size of 3: every outgoing protobuf chunk carries
        // at most 3 bytes. The sync start sends the battery status and the
        // V2 file list request, so there is one first chunk per message.
        let chunks = writtenProtobufChunks(fixture.transport)
        #expect(!chunks.isEmpty)
        #expect(chunks.allSatisfy { $0.dataOffset == 0 })
        #expect(chunks.allSatisfy { $0.bytes.count == 3 })
        // The payloads are larger than the forwarded chunk size of 3: with
        // the default max chunk size of 375 they would never be chunked.
        #expect(chunks.allSatisfy { $0.totalLength > 3 })
    }

    // MARK: - HealthKit export

    @Test
    func sendsCompletionEventWhenHealthKitRepositoryIsNil() async {
        // Without a HealthKit repository every parsed file still completes
        // so the sync pipeline can advance.
        let events = await downloadAndCollectEvents(named: "fit_type_68", data: Self.emptyFitFile)

        #expect(containsCompletionEvent(events))
        #expect(!containsFailedEvent(events))
    }

    @Test
    func exportsHrvSamplesForHrvFile() async {
        let healthKit = HealthKitRepositoryMock()
        let events = await downloadAndCollectEvents(
            named: "fit_type_68",
            data: Self.hrvFitFile,
            healthKit: healthKit
        )

        #expect(healthKit.exportHrvSampleSampleExportedHrvSampleVoidCallsCount == 2)
        #expect(containsCompletionEvent(events))
        #expect(!containsFailedEvent(events))
    }

    @Test
    func exportsWeightSamplesForWeightFile() async {
        let healthKit = HealthKitRepositoryMock()
        let events = await downloadAndCollectEvents(
            named: "fit_type_9",
            data: Self.weightFitFile,
            healthKit: healthKit
        )

        #expect(healthKit.exportWeightSampleSampleExportedWeightSampleVoidCallsCount == 1)
        #expect(containsCompletionEvent(events))
        #expect(!containsFailedEvent(events))
    }

    @Test
    func doesNotExportBloodPressureSamplesForBloodPressureFile() async {
        // Blood pressure export is dropped: the file still completes, but no
        // HealthKit export call is made for its samples.
        let healthKit = HealthKitRepositoryMock()
        let events = await downloadAndCollectEvents(
            named: "fit_type_14",
            data: Self.bloodPressureFitFile,
            healthKit: healthKit
        )

        #expect(healthKit.exportWeightSampleSampleExportedWeightSampleVoidCallsCount == 0)
        #expect(healthKit.exportHrvSampleSampleExportedHrvSampleVoidCallsCount == 0)
        #expect(healthKit.activitySampleExportCallsCount == 0)
        #expect(containsCompletionEvent(events))
        #expect(!containsFailedEvent(events))
    }

    @Test
    func sendsCompletionEventForMonitoringFileWithoutSamples() async {
        let healthKit = HealthKitRepositoryMock()
        let events = await downloadAndCollectEvents(
            named: "fit_type_32",
            data: Self.emptyFitFile,
            healthKit: healthKit
        )

        #expect(containsCompletionEvent(events))
        #expect(healthKit.activitySampleExportCallsCount == 0)
    }

    @Test
    func sendsCompletionEventAfterSuccessfulHealthKitExport() async {
        let healthKit = HealthKitRepositoryMock()
        let events = await downloadAndCollectEvents(
            named: "fit_type_32",
            data: Self.monitoringFitFile,
            healthKit: healthKit
        )

        #expect(healthKit.activitySampleExportCallsCount == 1)
        #expect(containsCompletionEvent(events))
        #expect(!containsFailedEvent(events))
    }

    @Test
    func sendsCompletionEventForFileWithoutTypedParser() async {
        // Workout files have no typed parser; the bytes are discarded after
        // the item is marked synced, which still counts as processed.
        let events = await downloadAndCollectEvents(named: "fit_type_5", data: Self.emptyFitFile)

        #expect(containsCompletionEvent(events))
        #expect(!containsFailedEvent(events))
    }

    @Test
    func sendsCompletionEventForUnknownFileType() async {
        let events = await downloadAndCollectEvents(named: "NOT_A_KNOWN_TYPE", data: Self.emptyFitFile)

        #expect(containsCompletionEvent(events))
        #expect(!containsFailedEvent(events))
    }

    // MARK: - Graceful stop

    @Test
    func stopMidDownloadLeavesInflightFileUnsyncedAndEndsIdle() async throws {
        let fixture = SyncFixture()

        var events: [FileProcessingEvent] = []
        let cancellable = fixture.service.fileProcessingEvents.sink { events.append($0) }

        let firstItem = itemWithUidAndType(uidMost: 101, typeName: "fit_type_32")
        let queuedItem = itemWithUidAndType(uidMost: 102, typeName: "fit_type_32")
        fixture.service.handleGFIDPacket(try itemListPacket(items: [firstItem, queuedItem]))
        #expect(pullRequestUids(fixture.transport) == [101])

        // The pull response pairs the transfer with the in-flight item.
        fixture.service.handleGFIDPacket(try pullItemResponsePacket(result: .success, transferHandle: 201))
        #expect(fixture.service.transferHandleToItem[201]?.uid == firstItem.uid)

        // The user stops mid-download: the queued item is dropped.
        fixture.service.requestStopSync()

        // The in-flight transfer runs to completion and its item is
        // recorded; the stop skips the import phase, so the item is NOT
        // marked synced and is pulled again in the next session. No queued
        // item's pull request goes out after the stop.
        await fixture.service.processDownloadedFile(
            result: FileV2DownloadedData(transferHandle: 201, data: Self.monitoringFitFile, success: true),
            handle: 201
        )
        #expect(modifyFlagsRequests(fixture.transport).isEmpty)
        #expect(pullRequestUids(fixture.transport) == [101])

        // The next incoming packet drains the stopped session: sync-complete
        // to the watch and the session ends idle, without the completion
        // event.
        fixture.service.handleGFIDPacket(try itemAddedPacket(items: []))

        #expect(systemEvents(fixture.transport).contains(.syncComplete))
        #expect(fixture.service.syncStateSubject.value == .idle)
        #expect(!events.contains { event in
            if case .allFilesProcessed = event { return true }
            return false
        })
        cancellable.cancel()
    }

    @Test
    func stopMidFileListDropsQueuedItemsSendsNoNewPullAndEndsIdle() throws {
        let fixture = SyncFixture()

        var states: [GarminSyncState] = []
        let stateCancellable = fixture.service.syncState.sink { states.append($0) }
        var events: [FileProcessingEvent] = []
        let eventCancellable = fixture.service.fileProcessingEvents.sink { events.append($0) }

        let firstItem = itemWithUidAndType(uidMost: 101, typeName: "fit_type_32")
        let queuedItem = itemWithUidAndType(uidMost: 102, typeName: "fit_type_32")
        fixture.service.handleGFIDPacket(try itemListPacket(items: [firstItem, queuedItem]))
        #expect(pullRequestUids(fixture.transport) == [101])

        // The user stops while the file list phase is still delivering.
        fixture.service.requestStopSync()

        // The outstanding pull fails; the stopped session must not request
        // the queued item and must end idle at the drain.
        fixture.service.handleGFIDPacket(try pullItemResponsePacket(result: .noAvailableResources))

        #expect(pullRequestUids(fixture.transport) == [101])
        #expect(systemEvents(fixture.transport).contains(.syncComplete))
        #expect(fixture.service.syncStateSubject.value == .idle)
        #expect(states.last == .idle)
        #expect(!states.contains { state in
            if case .failed = state { return true }
            return false
        })
        #expect(!events.contains { event in
            if case .allFilesProcessed = event { return true }
            return false
        })
        stateCancellable.cancel()
        eventCancellable.cancel()
    }

    @Test
    func paginationPageAfterStopSendsNoFileListReceivedAndNoPull() throws {
        let fixture = SyncFixture()

        var states: [GarminSyncState] = []
        let cancellable = fixture.service.syncState.sink { states.append($0) }

        let item = itemWithUidAndType(uidMost: 101, typeName: "fit_type_32")
        fixture.service.handleGFIDPacket(try itemListPacket(items: [item]))
        #expect(pullRequestUids(fixture.transport) == [101])

        fixture.service.requestStopSync()
        let stateCountAtStop = states.count

        // A pagination page arriving after the stop: no .fileListReceived
        // state, no new pull request, and the discovered list does not grow.
        fixture.service.handleGFIDPacket(try itemListPacket(items: [
            itemWithUidAndType(uidMost: 103, typeName: "fit_type_32"),
        ]))

        #expect(states.count == stateCountAtStop)
        #expect(pullRequestUids(fixture.transport) == [101])
        #expect(fixture.service.discoveredFilesSubject.value.count == 1)
        cancellable.cancel()
    }

    @Test
    func requestStopSyncWithoutActiveSessionIsNoOp() throws {
        let fixture = SyncFixture()

        fixture.service.requestStopSync()

        // No session is active: no state changes and nothing is sent.
        #expect(fixture.service.syncStateSubject.value == .idle)
        #expect(writtenEnvelopes(fixture.transport).isEmpty)

        // The stop did not leak into later traffic: a file list response
        // still reports and pulls normally.
        fixture.service.handleGFIDPacket(try itemListPacket(items: [
            itemWithUidAndType(uidMost: 101, typeName: "fit_type_32"),
        ]))
        #expect(fixture.service.syncStateSubject.value == .fileListReceived(1))
        #expect(pullRequestUids(fixture.transport) == [101])
    }

    @Test
    func requestStopSyncAfterCompletedSessionIsNoOp() async throws {
        let fixture = SyncFixture()

        // Complete a session normally: the single pull fails, the queue
        // drains, and the session completes. The empty import phase runs its
        // completion sequence in its own task.
        fixture.service.handleGFIDPacket(try itemListPacket(items: [
            itemWithUidAndType(uidMost: 101, typeName: "fit_type_32"),
        ]))
        fixture.service.handleGFIDPacket(try pullItemResponsePacket(result: .noAvailableResources))
        await waitUntil { systemEvents(fixture.transport).contains(.syncComplete) }
        #expect(systemEvents(fixture.transport).contains(.syncComplete))
        #expect(fixture.service.syncStateSubject.value == .fileListReceived(1))

        // The session is over: the stop changes nothing.
        let envelopesAtStop = writtenEnvelopes(fixture.transport).count
        fixture.service.requestStopSync()

        #expect(writtenEnvelopes(fixture.transport).count == envelopesAtStop)
        #expect(fixture.service.syncStateSubject.value == .fileListReceived(1))
    }

    @Test
    func cleanRestartAfterStopRequestsFilesFresh() async throws {
        let fixture = SyncFixture()
        let item = itemWithUidAndType(uidMost: 101, typeName: "fit_type_32")

        // Session 1: stopped mid-download, ends idle.
        fixture.service.handleGFIDPacket(try itemListPacket(items: [item]))
        fixture.service.handleGFIDPacket(try pullItemResponsePacket(result: .success, transferHandle: 201))
        fixture.service.requestStopSync()
        await fixture.service.processDownloadedFile(
            result: FileV2DownloadedData(transferHandle: 201, data: Self.monitoringFitFile, success: true),
            handle: 201
        )
        fixture.service.handleGFIDPacket(try itemAddedPacket(items: []))
        #expect(fixture.service.syncStateSubject.value == .idle)

        // Session 2: a new sync requests the file fresh.
        fixture.service.requestFileList()
        fixture.service.handleGFIDPacket(try itemListPacket(items: [item]))

        #expect(pullRequestUids(fixture.transport) == [101, 101])
        #expect(fixture.service.syncStateSubject.value == .fileListReceived(1))
    }

    // MARK: - Fixtures

    /// Minimal valid FIT file: header plus CRC, no data messages.
    private static let emptyFitFile: [UInt8] = [
        14, 32, 231, 82, 0, 0, 0, 0, 46, 70, 73, 84, 204, 106, 0, 0,
    ]

    /// FIT file containing one monitoring sample with a timestamp.
    private static let monitoringFitFile: [UInt8] = [
        14, 32, 231, 82, 18, 0, 0, 0, 46, 70, 73, 84, 76, 191, 64, 0, 0, 55, 0, 2, 253, 4, 134, 27, 1, 2, 0,
        16, 14, 0, 0, 70, 39, 176,
    ]

    /// FIT file containing two HRV value samples (50 ms and 45 ms).
    private static let hrvFitFile: [UInt8] = [
        14, 32, 231, 82, 26, 0, 0, 0, 46, 70, 73, 84,
        77, 25, 64, 0, 0, 115, 1, 2, 253, 4, 134, 0,
        2, 132, 0, 16, 14, 0, 0, 0, 25, 0, 76, 14,
        0, 0, 128, 22, 68, 155,
    ]

    /// FIT file containing one weight sample (75.5 kg, 18% fat, 22.5 BMI).
    private static let weightFitFile: [UInt8] = [
        14, 32, 231, 82, 29, 0, 0, 0, 46, 70, 73, 84,
        12, 255, 64, 0, 0, 30, 0, 4, 253, 4, 134, 0,
        2, 132, 1, 2, 132, 13, 2, 132, 0, 16, 14, 0,
        0, 126, 29, 8, 7, 225, 0, 248, 164,
    ]

    /// FIT file containing one blood pressure sample (120/80 mmHg).
    private static let bloodPressureFitFile: [UInt8] = [
        14, 32, 231, 82, 24, 0, 0, 0, 46, 70, 73, 84,
        204, 192, 64, 0, 0, 51, 0, 3, 253, 4, 134, 0,
        2, 132, 1, 2, 132, 0, 16, 14, 0, 0, 120, 0,
        80, 0, 249, 161,
    ]

    // MARK: - Helpers

    /// A service bound to a communicator whose GFDI service handle is
    /// registered, with the registration writes cleared from the transport.
    @MainActor
    private struct SyncFixture {
        let transport: CommunicatorTransportMock
        let repository: BLEGarminRepository
        let communicator: CommunicatorV2
        let service: GarminFileSyncService

        init(registerGFDI: Bool = true) {
            transport = CommunicatorTransportMock()
            repository = BLEGarminRepository(createCentral: false)
            communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
            repository.communicator = communicator
            service = GarminFileSyncService(bleRepository: repository)
            if registerGFDI {
                registerGFDIHandle(communicator)
                transport.writeDataUInt8VoidReceivedInvocations.removeAll()
            }
        }
    }

    /// Yields the main actor until the condition holds, or fails the test
    /// after the timeout: the import phase runs in its own task, so its
    /// effects appear asynchronously after the drain fires.
    private func waitUntil(_ condition: () -> Bool, timeoutMs: Int = 2_000) async {
        let deadline = Date().addingTimeInterval(TimeInterval(timeoutMs) / 1_000)
        while Date() < deadline {
            if condition() { return }
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }

    /// Marks the file-list phase as started without queueing any downloads,
    /// so a directly driven `processDownloadedFile` can reach the drain and
    /// start the import phase.
    private func seedFileListPhase(_ service: GarminFileSyncService) {
        guard let packet = try? itemListPacket(items: [itemWithGdxmlString("SETTINGS")]) else {
            Issue.record("failed to build the seeding item list packet")
            return
        }
        service.handleGFIDPacket(packet)
    }

    private func containsAllFilesProcessedEvent(_ events: [FileProcessingEvent]) -> Bool {
        events.contains { event in
            if case .allFilesProcessed = event { return true }
            return false
        }
    }

    /// Downloads one item through `processDownloadedFile` and collects the
    /// emitted file processing events, through the full two-phase flow: the
    /// download records the file, the drain starts the import phase, and the
    /// returned events include the import's completion.
    private func downloadAndCollectEvents(
        named typeName: String,
        data: [UInt8],
        healthKit: (any HealthKitRepository)? = nil
    ) async -> [FileProcessingEvent] {
        // handleGFIDPacket elaborates packets only with a communicator, so
        // the seeding needs the full fixture.
        let fixture = SyncFixture()
        fixture.service.healthKitRepository = healthKit
        seedFileListPhase(fixture.service)
        let handle: UInt32 = 42
        var item = GDI_Proto_FileAccess_ItemReference()
        var dataType = GDI_Proto_FileAccess_DataType()
        dataType.gdxmlString = typeName
        item.dataType = dataType
        fixture.service.transferHandleToItem[handle] = item

        var events: [FileProcessingEvent] = []
        let cancellable = fixture.service.fileProcessingEvents.sink { events.append($0) }
        await fixture.service.processDownloadedFile(
            result: FileV2DownloadedData(transferHandle: handle, data: data, success: true),
            handle: handle
        )
        await waitUntil { containsCompletionEvent(events) }
        cancellable.cancel()
        return events
    }

    /// One item list response mixing pullable and non-pullable types: three
    /// items pass the pull filter, five do not.
    private func mixedPullableItems() -> [GDI_Proto_FileAccess_ItemReference] {
        [
            itemWithGdxmlString("fit_type_4"), // activity: pullable
            itemWithGdxmlString("fit_type_5"), // workouts: not pullable
            itemWithGdxmlString("SETTINGS"), // no matching pullable type name
            itemWithFormat(key: 5), // TYPE_5: unknown type
            itemWithFormat(key: 3), // DEVICE_XML: not pullable
            itemWithGdxmlStringKey(7, gdxmlString: "fit_type_9"), // weight: pullable
            itemWithGdxmlStringKey(7), // resolved through the response name map: pullable
            itemWithGdxmlStringKey(99), // unresolved key: not pullable
        ]
    }

    private func itemWithGdxmlString(_ typeName: String) -> GDI_Proto_FileAccess_ItemReference {
        var item = GDI_Proto_FileAccess_ItemReference()
        var dataType = GDI_Proto_FileAccess_DataType()
        dataType.gdxmlString = typeName
        item.dataType = dataType
        return item
    }

    private func itemWithFormat(key: UInt32) -> GDI_Proto_FileAccess_ItemReference {
        var item = GDI_Proto_FileAccess_ItemReference()
        var dataType = GDI_Proto_FileAccess_DataType()
        dataType.format = .dataXfer
        dataType.gdxmlStringKey = key
        item.dataType = dataType
        return item
    }

    private func itemWithGdxmlStringKey(
        _ key: UInt32,
        gdxmlString: String? = nil
    ) -> GDI_Proto_FileAccess_ItemReference {
        var item = GDI_Proto_FileAccess_ItemReference()
        var dataType = GDI_Proto_FileAccess_DataType()
        dataType.gdxmlStringKey = key
        if let gdxmlString {
            dataType.gdxmlString = gdxmlString
        }
        item.dataType = dataType
        return item
    }

    private func itemWithUidAndType(
        uidMost: UInt64,
        typeName: String
    ) -> GDI_Proto_FileAccess_ItemReference {
        var item = GDI_Proto_FileAccess_ItemReference()
        var uid = GDI_Proto_DataTypes_UUID()
        uid.mostSignificant = uidMost
        uid.leastSignificant = 1
        item.uid = uid
        var dataType = GDI_Proto_FileAccess_DataType()
        dataType.gdxmlString = typeName
        item.dataType = dataType
        return item
    }

    private func itemListPacket(items: [GDI_Proto_FileAccess_ItemReference]) throws -> [UInt8] {
        var response = GDI_Proto_FileAccess_ItemListResponse()
        response.items = items
        var service = GDI_Proto_FileAccess_Service()
        service.itemListResponse = response
        return try protobufPacket(for: service)
    }

    private func itemAddedPacket(items: [GDI_Proto_FileAccess_ItemReference]) throws -> [UInt8] {
        var notification = GDI_Proto_FileAccess_ItemAddedNotification()
        notification.items = items
        var service = GDI_Proto_FileAccess_Service()
        service.itemAddedNotification = notification
        return try protobufPacket(for: service)
    }

    private func pullItemResponsePacket(
        result: GDI_Proto_FileAccess_ItemAccessResult,
        transferHandle: UInt32 = 0
    ) throws -> [UInt8] {
        var response = GDI_Proto_FileAccess_PullItemDataResponse()
        response.result = result
        response.transferHandle = transferHandle
        var service = GDI_Proto_FileAccess_Service()
        service.pullItemResponse = response
        return try protobufPacket(for: service)
    }

    /// The watch sync button notification (M5 trigger).
    private func syncButtonPacket() throws -> [UInt8] {
        var service = GDI_Proto_FileAccess_Service()
        service.syncButtonNotification = GDI_Proto_FileAccess_SyncButtonNotification()
        return try protobufPacket(for: service)
    }

    /// A device-information packet as the watch sends it: envelope type
    /// deviceInformation with the field body and no leading message id.
    private func deviceInformationPacket(maxPacketSize: UInt16) throws -> [UInt8] {
        var writer = MessageWriter()
        writer.writeShort(150) // protocolVersion
        writer.writeShort(1) // productNumber
        writer.writeInt(12_345) // unitNumber
        writer.writeShort(7_791) // softwareVersion
        writer.writeShort(maxPacketSize)
        try writer.writeString("Watch") // bluetoothFriendlyName
        try writer.writeString("Watch") // deviceName
        try writer.writeString("Fenix") // deviceModel
        return GFDIEnvelope.build(messageType: GarminMessageId.deviceInformation.rawValue, body: writer.bytes)
    }

    /// Wraps a file access service into a complete incoming GFDI protobuf
    /// packet, the same shape the watch sends for item list responses.
    private func protobufPacket(for service: GDI_Proto_FileAccess_Service) throws -> [UInt8] {
        var smart = GDI_Proto_Smart_Smart()
        smart.fileAccessService = service
        let data = try smart.serializedData()
        var writer = MessageWriter()
        writer.writeShort(1)
        writer.writeInt(0)
        writer.writeInt(UInt32(data.count))
        writer.writeInt(UInt32(data.count))
        writer.writeBytes([UInt8](data))
        return GFDIEnvelope.build(
            messageType: GarminMessageId.protobufResponse.rawValue,
            body: writer.bytes
        )
    }

    // MARK: - Written-message decoders

    /// Every GFDI envelope written to the transport since the invocation
    /// list was last cleared, in write order. Only `sendMessage` output
    /// (service handle byte plus COBS fragments) is part of the stream
    /// decoded here: handle-management writes (handle 0, e.g. the service
    /// registration) are raw bytes and would corrupt the COBS decode stream,
    /// so they are skipped instead of cleared manually.
    private func writtenEnvelopes(_ transport: CommunicatorTransportMock) -> [(messageType: UInt16, body: [UInt8])] {
        var fragments: [UInt8] = []
        for invocation in transport.writeDataUInt8VoidReceivedInvocations {
            guard let handle = invocation.first, handle != 0 else { continue }
            fragments.append(contentsOf: invocation.dropFirst())
        }
        let decoder = CobsCoDec()
        decoder.receivedBytes(fragments)
        var envelopes: [(messageType: UInt16, body: [UInt8])] = []
        while let packet = decoder.retrieveMessage() {
            guard let parsed = try? GFDIEnvelope.parse(packet) else { continue }
            envelopes.append(parsed)
        }
        return envelopes
    }

    /// Decodes every GFDI protobuf message written to the transport and
    /// returns the parsed Smart payloads in write order. Chunked payloads
    /// cannot be parsed as a complete Smart and are skipped.
    private func writtenSmartMessages(_ transport: CommunicatorTransportMock) -> [GDI_Proto_Smart_Smart] {
        var messages: [GDI_Proto_Smart_Smart] = []
        for envelope in writtenEnvelopes(transport)
            where envelope.messageType == GarminMessageId.protobufRequest.rawValue
        {
            var reader = MessageReader(envelope.body)
            guard
                let _ = try? reader.readShort(),
                let _ = try? reader.readInt(),
                let _ = try? reader.readInt(),
                let length = try? reader.readInt(),
                Int(length) <= reader.remaining,
                let bytes = try? reader.readBytes(Int(length)),
                let smart = try? GDI_Proto_Smart_Smart(serializedData: Data(bytes)) else
            {
                continue
            }
            messages.append(smart)
        }
        return messages
    }

    /// The outgoing protobuf chunks written to the transport, decoded from
    /// their envelope bodies.
    private func writtenProtobufChunks(
        _ transport: CommunicatorTransportMock
    ) -> [(requestId: UInt16, dataOffset: UInt32, totalLength: UInt32, bytes: [UInt8])] {
        var chunks: [(UInt16, UInt32, UInt32, [UInt8])] = []
        for envelope in writtenEnvelopes(transport)
            where envelope.messageType == GarminMessageId.protobufRequest.rawValue
        {
            var reader = MessageReader(envelope.body)
            guard
                let requestId = try? reader.readShort(),
                let dataOffset = try? reader.readInt(),
                let totalLength = try? reader.readInt(),
                let length = try? reader.readInt(),
                Int(length) <= reader.remaining,
                let bytes = try? reader.readBytes(Int(length)) else
            {
                continue
            }
            chunks.append((requestId, dataOffset, totalLength, bytes))
        }
        return chunks
    }

    /// The filter types of every legacy filter message written, in order.
    private func filterTypes(_ transport: CommunicatorTransportMock) -> [FilterMessage.FilterType] {
        writtenEnvelopes(transport).compactMap { envelope in
            guard envelope.messageType == GarminMessageId.filter.rawValue, let first = envelope.body.first else {
                return nil
            }
            return FilterMessage.FilterType(rawValue: first)
        }
    }

    /// The system event types written to the watch, in order.
    private func systemEvents(_ transport: CommunicatorTransportMock) -> [SystemEventType] {
        writtenEnvelopes(transport).compactMap { envelope in
            guard envelope.messageType == GarminMessageId.systemEvent.rawValue else { return nil }
            var reader = MessageReader(envelope.body)
            guard let _ = try? reader.readShort(), let raw = try? reader.readByte() else { return nil }
            return SystemEventType(rawValue: raw)
        }
    }

    private func supportedFileTypesRequestCount(_ transport: CommunicatorTransportMock) -> Int {
        writtenEnvelopes(transport).filter {
            $0.messageType == GarminMessageId.supportedFileTypesRequest.rawValue
        }.count
    }

    /// The device-information replies written to the watch, with the identity
    /// strings the reply carries.
    private func deviceInformationReplies(
        _ transport: CommunicatorTransportMock
    ) -> [(bluetoothName: String, manufacturer: String, device: String)] {
        var replies: [(String, String, String)] = []
        for envelope in writtenEnvelopes(transport)
            where envelope.messageType == GarminMessageId.response.rawValue
        {
            var reader = MessageReader(envelope.body)
            guard
                let original = try? reader.readShort(),
                original == GarminMessageId.deviceInformation.rawValue,
                let _ = try? reader.readByte(), // status
                let _ = try? reader.readShort(), // our protocol version
                let _ = try? reader.readShort(), // our product number
                let _ = try? reader.readInt(), // our unit number
                let _ = try? reader.readShort(), // our software version
                let _ = try? reader.readShort(), // our max packet size
                let bluetoothName = try? reader.readString(),
                let manufacturer = try? reader.readString(),
                let device = try? reader.readString() else
            {
                continue
            }
            replies.append((bluetoothName, manufacturer, device))
        }
        return replies
    }

    /// The uids of every pull-item request written to the watch so far, in
    /// write order.
    private func pullRequestUids(_ transport: CommunicatorTransportMock) -> [UInt64] {
        writtenSmartMessages(transport)
            .filter { $0.fileAccessService.hasPullItemRequest }
            .map { $0.fileAccessService.pullItemRequest.item.uid.mostSignificant }
    }

    /// The modify-flags requests written to the watch so far.
    private func modifyFlagsRequests(_ transport: CommunicatorTransportMock)
        -> [GDI_Proto_FileAccess_ModifyFlagsRequest]
    {
        writtenSmartMessages(transport)
            .filter { $0.fileAccessService.hasModifyFlagsRequest }
            .map { $0.fileAccessService.modifyFlagsRequest }
    }

    private func batteryStatusSmartCount(_ transport: CommunicatorTransportMock) -> Int {
        writtenSmartMessages(transport).filter { smart in
            smart.deviceStatusService.hasRemoteDeviceBatteryStatusRequest
        }.count
    }

    private func containsCompletionEvent(_ events: [FileProcessingEvent]) -> Bool {
        events.contains { event in
            if case .exportedToHealthKit = event { return true }
            return false
        }
    }

    private func containsFailedEvent(_ events: [FileProcessingEvent]) -> Bool {
        events.contains { event in
            if case .failed = event { return true }
            return false
        }
    }
}

/// Registers the GFDI service handle on the communicator so outgoing
/// messages actually reach the transport mock. Triggers the GFDI-ready
/// initialization. Free function so the nested SyncFixture can call it.
private func registerGFDIHandle(_ communicator: CommunicatorV2) {
    let receive = characteristicUUID("6A4E2810-667B-11E3-949A-0800200C9A66")
    let transmit = characteristicUUID("6A4E2820-667B-11E3-949A-0800200C9A66")
    _ = communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
    var writer = MessageWriter()
    writer.writeByte(HandleRequestType.registerMLResp.rawValue)
    writer.writeLong(HandleManagementMessage.clientID)
    writer.writeShort(CommunicatorService.gfdi.rawValue)
    writer.writeByte(0)
    writer.writeByte(0x01)
    _ = communicator.didReceive(from: receive, [0x00] + writer.bytes)
}

private func characteristicUUID(_ string: String) -> UUID {
    guard let uuid = UUID(uuidString: string) else {
        Issue.record("Invalid test UUID: \(string)")
        return UUID()
    }
    return uuid
}

extension HealthKitRepositoryMock {
    fileprivate var activitySampleExportCallsCount: Int {
        exportActivitySampleTimestampDateHeartRateIntCaloriesDoubleStepsIntDistanceDoubleActiveTimeDoubleVoidCallsCount
    }

    fileprivate func failActivitySampleExport() {
        exportActivitySampleTimestampDateHeartRateIntCaloriesDoubleStepsIntDistanceDoubleActiveTimeDoubleVoidClosure =
            { _, _, _, _, _, _ in throw TestError.testError }
    }
}
