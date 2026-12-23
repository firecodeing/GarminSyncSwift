import Foundation
import GarminProtobuf
import Testing
@testable import Data
@testable import Domain
@testable import GarminCore

private enum TestError: Error {
    case testError
}

struct GarminFileSyncServiceTests {
    // MARK: - Basic behavior

    @Test
    func requestFileListDoesNotCrashWithoutCommunicator() async {
        let fixture = await makeFixture(wiresCommunicator: false)

        await fixture.service.requestFileList()

        #expect(await currentValue(of: fixture.service.syncState) == .idle)
    }

    @Test
    func resetClearsState() async {
        let fixture = await makeFixture(wiresCommunicator: false)
        await fixture.service.requestFileList()

        await fixture.service.reset()

        #expect(await currentValue(of: fixture.service.syncState) == .idle)
        #expect(await currentValue(of: fixture.service.discoveredFiles) == [])
        // The helper wraps the replayed element in an outer optional, so a
        // nil current value arrives as .some(nil).
        #expect(await currentValue(of: fixture.service.downloadProgress) == .some(nil))
    }

    @Test
    func requestFileListTriggersHealthKitAuthOnce() async {
        let fixture = await makeFixture()
        let healthKit = HealthKitRepositoryMock()
        fixture.service.healthKitRepository = healthKit

        await fixture.service.requestFileList()
        await fixture.service.requestFileList()

        #expect(await waitUntil { healthKit.requestAuthorizationVoidCallsCount == 1 })
        #expect(healthKit.requestAuthorizationVoidCallsCount == 1)
    }

    @Test
    func handleGFIDPacketIgnoresInvalidPackets() async {
        let fixture = await makeFixture()

        await sendPacket(fixture, [0x00, 0x01, 0x02])

        #expect(await currentValue(of: fixture.service.syncState) == .idle)
    }

    // MARK: - File list collection

    @Test
    func itemListRequestsFilesOneAtATime() async throws {
        let fixture = await makeFixture()

        let items = [
            itemWithUidAndType(uidMost: 101, typeName: "fit_type_4"),
            itemWithUidAndType(uidMost: 102, typeName: "fit_type_4"),
            itemWithUidAndType(uidMost: 103, typeName: "fit_type_4"),
        ]
        await sendPacket(fixture, try itemListPacket(items: items))

        // Exactly one pull request goes out, for the first item: the watch
        // rejects batches of simultaneous pull requests, so files must be
        // requested one at a time. A batch implementation requests all three.
        #expect(await pullRequestUids(fixture) == [101])
    }

    @Test
    func awaitingTransferWithoutPendingItemIsRetriedWhenItemArrives() async throws {
        let fixture = await makeFixture()

        // A transfer handle arrives while no pull item is outstanding.
        await sendPacket(fixture, try pullItemResponsePacket(result: .success, transferHandle: 103))
        #expect(await onBLEQueue(fixture.repository) { fixture.service.transferHandleToItem[103] == nil })

        // A newly discovered file arrives; the pending transfer pairs with it.
        let discoveredItem = itemWithUidAndType(uidMost: 103, typeName: "fit_type_4")
        await sendPacket(fixture, try itemListPacket(items: [discoveredItem]))

        #expect(
            await onBLEQueue(fixture.repository) {
                fixture.service.transferHandleToItem[103]?.uid == discoveredItem.uid
            }
        )
    }

    @Test
    func discoveredFilesStreamEmits() async throws {
        let fixture = await makeFixture()
        let collector = StreamCollector<[GarminSyncFile]>()
        _ = startCollecting(fixture.service.discoveredFiles, into: collector)
        // The stream replays its current value on subscription.
        #expect(await waitUntil { collector.count >= 1 })

        await sendPacket(fixture, try itemListPacket(items: [itemWithUidAndType(uidMost: 101, typeName: "fit_type_4")]))

        #expect(await waitUntil { collector.values.last?.count == 1 })
        #expect(collector.values.last?.first?.type == .activity)
    }

    @Test
    func itemListResponseSendsPullableFileCount() async throws {
        let fixture = await makeFixture()
        let items = mixedPullableItems()

        await sendPacket(fixture, try itemListPacket(items: items))

        #expect(items.count == 8)
        #expect(await currentValue(of: fixture.service.syncState) == .fileListReceived(3))
    }

    @Test
    func discoveredFilesContainsOnlyPullableItems() async throws {
        let fixture = await makeFixture()
        let items = mixedPullableItems()

        await sendPacket(fixture, try itemListPacket(items: items))

        // Only the three pullable items are listed (activity, weight, and
        // the weight entry resolved through the response name map);
        // non-pullable items such as workouts, settings, and unknown types
        // are hidden, and every listed file has a resolvable type.
        let files = await currentValue(of: fixture.service.discoveredFiles) ?? []
        let types = files.map(\.type)
        #expect(types.count == 3)
        #expect(!types.contains(.unknown))
    }

    @Test
    func pullableFileCountAccumulatesAcrossItemListPages() async throws {
        let fixture = await makeFixture()
        let collector = StreamCollector<GarminSyncState>()
        _ = startCollecting(fixture.service.syncState, into: collector)
        #expect(await waitUntil { collector.count >= 1 })

        await sendPacket(fixture, try itemListPacket(items: [
            itemWithGdxmlString("fit_type_4"),
            itemWithGdxmlString("fit_type_5"),
        ]))
        await sendPacket(fixture, try itemListPacket(items: [
            itemWithGdxmlString("fit_type_68"),
        ]))

        #expect(collector.values.contains(.fileListReceived(1)))
        #expect(await currentValue(of: fixture.service.syncState) == .fileListReceived(2))
        #expect((await currentValue(of: fixture.service.discoveredFiles))?.count == 2)
    }

    @Test
    func itemAddedNotificationSendsPullableFileCount() async throws {
        let fixture = await makeFixture()

        await sendPacket(fixture, try itemAddedPacket(items: [
            itemWithGdxmlString("fit_type_68"),
            itemWithGdxmlString("fit_type_5"),
        ]))

        #expect(await currentValue(of: fixture.service.syncState) == .fileListReceived(1))
        #expect((await currentValue(of: fixture.service.discoveredFiles))?.count == 1)
    }

    @Test
    func resetSyncedFlagsClearsSyncedFlagOnEveryListedItem() async throws {
        let fixture = await makeFixture()

        let firstItem = itemWithUidAndType(uidMost: 101, typeName: "fit_type_4")
        let secondItem = itemWithUidAndType(uidMost: 102, typeName: "fit_type_32")

        await fixture.service.resetSyncedFlags()

        // The reset lists every item, including ones already marked
        // synced: the list request must not exclude the synced flag.
        let listRequests = await onBLEQueue(fixture.repository) {
            writtenSmartMessages(fixture.transport).filter { $0.fileAccessService.hasItemListRequest }
        }
        #expect(listRequests.count == 1)
        #expect(listRequests.first?.fileAccessService.itemListRequest.excludeAllFlags.isEmpty == true)

        // The listed items get their synced flag cleared instead of being
        // queued for download.
        await sendPacket(fixture, try itemListPacket(items: [firstItem, secondItem]))

        let flagClears = await onBLEQueue(fixture.repository) {
            writtenSmartMessages(fixture.transport).filter {
                $0.fileAccessService.hasModifyFlagsRequest
            }
        }
        #expect(
            flagClears.map { $0.fileAccessService.modifyFlagsRequest.uid.mostSignificant } == [101, 102]
        )
        for request in flagClears.map(\.fileAccessService.modifyFlagsRequest) {
            #expect(request.clearFlags_p.map { $0.mostSignificant } == [FileSyncServiceHandler.flagsSynced])
            #expect(request.setFlags.isEmpty)
        }
        #expect(await pullRequestUids(fixture).isEmpty)
    }

    @Test
    func requestFileListIsSuppressedDuringSyncedFlagsReset() async throws {
        let fixture = await makeFixture()

        await fixture.service.resetSyncedFlags()
        fixture.transport.writeDataUInt8VoidReceivedInvocations.removeAll()

        // A sync started while the reset lists the watch items must not
        // open a second, concurrent item list session: both would share
        // the handler's pagination state.
        await fixture.service.requestFileList()

        #expect(
            await onBLEQueue(fixture.repository) {
                writtenSmartMessages(fixture.transport).filter {
                    $0.fileAccessService.hasItemListRequest
                }.isEmpty
            }
        )
        #expect(await onBLEQueue(fixture.repository) { batteryStatusSmartCount(fixture.transport) } == 0)
        #expect(await currentValue(of: fixture.service.syncState) == .idle)
    }

    @Test
    func resetSyncedFlagsIsSuppressedDuringParkedSyncStart() async throws {
        let fixture = await makeFixture(registerGFDI: false)

        // The sync start is parked until the GFDI service is registered;
        // a reset must not start while that start is pending.
        await fixture.service.requestFileList()
        await fixture.service.resetSyncedFlags()

        #expect(await onBLEQueue(fixture.repository) { writtenEnvelopes(fixture.transport).isEmpty })
    }

    // MARK: - Download processing (B1/B2, FLAG-9, A5)

    @Test
    func failedDownloadResultSkipsItemWithoutEventOrMarkSynced() async throws {
        let fixture = await makeFixture()
        let handle: UInt32 = 42
        let item = itemWithUidAndType(uidMost: 101, typeName: "fit_type_4")
        try await pairTransfer(fixture, handle: handle, item: item)

        let collector = StreamCollector<FileProcessingEvent>()
        _ = startCollecting(fixture.service.fileProcessingEvents, into: collector)
        await settleCollector()

        await fixture.service.completeTransferForTest(handle: handle, item: item, data: [0x00, 0x01], success: false)

        // B1: a failed transfer skips the item on first failure — log only,
        // no per-item event, and no mark-synced request reaches the watch.
        // The session still completes at drain.
        #expect(await waitUntil { collector.values == [.allFilesProcessed] })
        #expect(await onBLEQueue(fixture.repository) { modifyFlagsRequests(fixture.transport).isEmpty })
    }

    @Test
    func emptyDownloadDataSkipsItemWithoutEventOrMarkSynced() async throws {
        let fixture = await makeFixture()
        let handle: UInt32 = 42
        let item = itemWithUidAndType(uidMost: 101, typeName: "fit_type_4")
        try await pairTransfer(fixture, handle: handle, item: item)

        let collector = StreamCollector<FileProcessingEvent>()
        _ = startCollecting(fixture.service.fileProcessingEvents, into: collector)
        await settleCollector()

        await fixture.service.completeTransferForTest(handle: handle, item: item, data: [], success: true)

        // An empty transfer is skipped like a failed one: no per-item
        // event, no mark-synced; the session still completes at drain.
        #expect(await waitUntil { collector.values == [.allFilesProcessed] })
        #expect(await onBLEQueue(fixture.repository) { modifyFlagsRequests(fixture.transport).isEmpty })
    }

    @Test
    func unidentifiableItemIsDroppedWithoutEvent() async {
        let fixture = await makeFixture()

        let collector = StreamCollector<FileProcessingEvent>()
        _ = startCollecting(fixture.service.fileProcessingEvents, into: collector)
        await settleCollector()

        // No transferHandleToItem entry: without an identifiable item there
        // is nothing to record.
        await fixture.service.completeTransferForTest(handle: 99, item: nil, data: [0x00], success: true)

        #expect(collector.values.isEmpty)
    }

    @Test
    func parseFailureLeavesItemUnsyncedAndSkipsMarkSynced() async throws {
        let fixture = await makeFixture()
        let handle: UInt32 = 42
        let item = itemWithUidAndType(uidMost: 101, typeName: "fit_type_4")
        try await pairTransfer(fixture, handle: handle, item: item)

        let collector = StreamCollector<FileProcessingEvent>()
        _ = startCollecting(fixture.service.fileProcessingEvents, into: collector)
        await settleCollector()

        await fixture.service.completeTransferForTest(
            handle: handle, item: item, data: [0x00, 0x01, 0x02, 0x03], success: true
        )

        // The download event was emitted, but the parse failure is log-only:
        // the item is never marked synced or counted as processed. The
        // import phase still ran to the end of the session, which completes
        // at drain.
        #expect(await waitUntil { collector.values.contains { containsAllFilesProcessed($0) } })
        #expect(collector.values.contains { event in
            if case .downloaded = event { return true }
            return false
        })
        #expect(!collector.values.contains { event in
            if case .persistedLocally = event { return true }
            if case .exportedToHealthKit = event { return true }
            return false
        })
        #expect(await onBLEQueue(fixture.repository) { modifyFlagsRequests(fixture.transport).isEmpty })
    }

    @Test
    func successfulDownloadMarksItemSyncedAndEmitsCompletionEvent() async throws {
        let fixture = await makeFixture()
        let handle: UInt32 = 42
        let item = itemWithUidAndType(uidMost: 101, typeName: "fit_type_32")
        try await pairTransfer(fixture, handle: handle, item: item)

        let collector = StreamCollector<FileProcessingEvent>()
        _ = startCollecting(fixture.service.fileProcessingEvents, into: collector)
        await settleCollector()

        await fixture.service.completeTransferForTest(
            handle: handle, item: item, data: Self.monitoringFitFile, success: true
        )

        // B2: the download phase records the file; the import phase marks it
        // synced after the successful import, and the file counts as
        // processed.
        #expect(
            await waitUntil {
                await onBLEQueue(fixture.repository) { modifyFlagsRequests(fixture.transport).count == 1 }
            }
        )
        let flags = await onBLEQueue(fixture.repository) { modifyFlagsRequests(fixture.transport) }
        #expect(flags.count == 1)
        #expect(flags.first?.setFlags.map { $0.mostSignificant } == [FileSyncServiceHandler.flagsSynced])
        #expect(flags.first?.clearFlags_p.isEmpty == true)
        #expect(await waitUntil { collector.values.contains { containsCompletionEvent($0) } })
    }

    @Test
    func healthKitExportFailureStillMarksItemSyncedAndCompletesFile() async throws {
        let fixture = await makeFixture()
        let healthKit = HealthKitRepositoryMock()
        healthKit.failActivitySampleExport()
        fixture.service.healthKitRepository = healthKit
        let handle: UInt32 = 42
        let item = itemWithUidAndType(uidMost: 101, typeName: "fit_type_32")
        try await pairTransfer(fixture, handle: handle, item: item)

        let collector = StreamCollector<FileProcessingEvent>()
        _ = startCollecting(fixture.service.fileProcessingEvents, into: collector)
        await settleCollector()

        await fixture.service.completeTransferForTest(
            handle: handle, item: item, data: Self.monitoringFitFile, success: true
        )

        // B2: HealthKit export is best-effort — the item is already marked
        // synced and the file still counts as processed.
        #expect(
            await waitUntil {
                await onBLEQueue(fixture.repository) { modifyFlagsRequests(fixture.transport).count == 1 }
            }
        )
        #expect(await onBLEQueue(fixture.repository) { modifyFlagsRequests(fixture.transport).count } == 1)
        #expect(await waitUntil { collector.values.contains { containsCompletionEvent($0) } })
        #expect(!collector.values.contains { containsFailedEvent($0) })
    }

    @Test
    func healthKitExportFailureForHrvStillCompletesFile() async throws {
        let healthKit = HealthKitRepositoryMock()
        healthKit.exportHrvSampleSampleExportedHrvSampleVoidThrowableError = TestError.testError
        let events = try await downloadAndCollectEvents(
            named: "fit_type_68",
            data: Self.hrvFitFile,
            healthKit: healthKit
        )

        #expect(events.contains { containsCompletionEvent($0) })
        #expect(!events.contains { containsFailedEvent($0) })
    }

    @Test
    func healthKitExportFailureForWeightStillCompletesFile() async throws {
        let healthKit = HealthKitRepositoryMock()
        healthKit.exportWeightSampleSampleExportedWeightSampleVoidThrowableError = TestError.testError
        let events = try await downloadAndCollectEvents(
            named: "fit_type_9",
            data: Self.weightFitFile,
            healthKit: healthKit
        )

        #expect(events.contains { containsCompletionEvent($0) })
        #expect(!events.contains { containsFailedEvent($0) })
    }

    @Test
    func persistSuccessEmitsPersistedLocallyAndCompletesFile() async throws {
        let fixture = await makeFixture()
        let persistence = GarminSyncPersistenceRepositoryMock()
        fixture.service.syncPersistenceService = persistence
        let handle: UInt32 = 42
        let item = itemWithUidAndType(uidMost: 101, typeName: "fit_type_32")
        try await pairTransfer(fixture, handle: handle, item: item)

        let collector = StreamCollector<FileProcessingEvent>()
        _ = startCollecting(fixture.service.fileProcessingEvents, into: collector)
        await settleCollector()

        await fixture.service.completeTransferForTest(
            handle: handle, item: item, data: Self.monitoringFitFile, success: true
        )
        #expect(
            await waitUntil {
                persistence.persistResultFitParseResultDeviceIdStringDeviceNameStringVoidCallsCount == 1
            }
        )
        #expect(persistence.persistResultFitParseResultDeviceIdStringDeviceNameStringVoidCallsCount == 1)
        #expect(collector.values.contains { event in
            if case .persistedLocally = event { return true }
            return false
        })
        #expect(await waitUntil { collector.values.contains { containsCompletionEvent($0) } })
    }

    @Test
    func persistFailureEmitsTransientAlertAndLeavesItemUnsynced() async throws {
        let fixture = await makeFixture()
        let persistence = GarminSyncPersistenceRepositoryMock()
        persistence.persistResultFitParseResultDeviceIdStringDeviceNameStringVoidThrowableError = TestError.testError
        fixture.service.syncPersistenceService = persistence
        let handle: UInt32 = 42
        let item = itemWithUidAndType(uidMost: 101, typeName: "fit_type_32")
        try await pairTransfer(fixture, handle: handle, item: item)

        let events = StreamCollector<FileProcessingEvent>()
        _ = startCollecting(fixture.service.fileProcessingEvents, into: events)
        let alerts = StreamCollector<TransientAlert>()
        _ = startCollecting(fixture.service.transientAlerts, into: alerts)
        await settleCollector()

        await fixture.service.completeTransferForTest(
            handle: handle, item: item, data: Self.monitoringFitFile, success: true
        )

        // FLAG-9: the persist section failed — the transient alert is
        // emitted and the item is NOT marked synced, so it is pulled again
        // on the next sync. The alert is pure data; Presentation maps it to
        // the localized "Sync Error" / "Could not save %@" texts (A4).
        #expect(await waitUntil { alerts.count == 1 })
        #expect(alerts.values.first == .persistFailed(fileType: .monitor))
        #expect(await onBLEQueue(fixture.repository) { modifyFlagsRequests(fixture.transport).isEmpty })
        // The session still completes at drain; the failed item is never
        // marked synced or counted as processed.
        #expect(await waitUntil { events.values.contains { containsAllFilesProcessed($0) } })
        #expect(!events.values.contains { event in
            if case .persistedLocally = event { return true }
            return false
        })
    }

    @Test
    func nonFitDownloadIsExportedToDirectoryAndMarkedSynced() async throws {
        let fixture = await makeFixture()
        let exportRepository = GarminFileExportRepositoryMock()
        fixture.service.fileExportRepository = exportRepository
        let handle: UInt32 = 42
        let item = itemWithUidAndType(uidMost: 1, typeName: "DEVICE_XML")
        // DEVICE_XML is not a pulled type: the packet flow never pairs the
        // handle, and completeTransferForTest injects the item mapping.
        try await pairTransfer(fixture, handle: handle, item: item, expectsPairing: false)

        let collector = StreamCollector<FileProcessingEvent>()
        _ = startCollecting(fixture.service.fileProcessingEvents, into: collector)
        await settleCollector()

        // XML content sniffs to the "xml" extension; the item has no modified
        // time and a uid whose upper 32 bits are zero, so no file date.
        let xmlData: [UInt8] = [0x3C, 0x3F, 0x78, 0x6D, 0x6C, 0x20, 0x76, 0x65, 0x72, 0x73, 0x69, 0x6F, 0x6E]
        await fixture.service.completeTransferForTest(handle: handle, item: item, data: xmlData, success: true)

        // A5: the non-FIT download is written to the export directory with
        // the Gadgetbridge naming, then marked synced (B2).
        #expect(
            await waitUntil {
                exportRepository.exportDownloadDataUInt8DescriptorExportDescriptorVoidCallsCount == 1
            }
        )
        #expect(exportRepository.exportDownloadDataUInt8DescriptorExportDescriptorVoidCallsCount == 1)
        let arguments = try #require(
            exportRepository.exportDownloadDataUInt8DescriptorExportDescriptorVoidReceivedArguments
        )
        #expect(arguments.data == xmlData)
        #expect(arguments.descriptor.typeName == "DEVICE_XML")
        #expect(arguments.descriptor.date == nil)
        #expect(arguments.descriptor.suffix == "00000000-0000-0001-0000-000000000001")
        #expect(arguments.descriptor.fileExtension == "xml")
        #expect(await onBLEQueue(fixture.repository) { modifyFlagsRequests(fixture.transport).count } == 1)
        #expect(await waitUntil { collector.values.contains { containsCompletionEvent($0) } })
    }

    @Test
    func exportWriteFailureLeavesItemUnsynced() async throws {
        let fixture = await makeFixture()
        let exportRepository = GarminFileExportRepositoryMock()
        exportRepository.exportDownloadDataUInt8DescriptorExportDescriptorVoidThrowableError = TestError.testError
        fixture.service.fileExportRepository = exportRepository
        let handle: UInt32 = 42
        let item = itemWithUidAndType(uidMost: 1, typeName: "DEVICE_XML")
        // DEVICE_XML is not a pulled type: the packet flow never pairs the
        // handle, and completeTransferForTest injects the item mapping.
        try await pairTransfer(fixture, handle: handle, item: item, expectsPairing: false)

        let collector = StreamCollector<FileProcessingEvent>()
        _ = startCollecting(fixture.service.fileProcessingEvents, into: collector)
        await settleCollector()

        let xmlData: [UInt8] = [0x3C, 0x3F, 0x78, 0x6D, 0x6C]
        await fixture.service.completeTransferForTest(handle: handle, item: item, data: xmlData, success: true)

        // The export-write failure leaves the item unsynced — no mark-synced
        // request reaches the watch — and, per the drain contract (B1), the
        // session still completes at drain.
        #expect(await waitUntil { collector.values.contains { containsCompletionEvent($0) } })
        #expect(await onBLEQueue(fixture.repository) { modifyFlagsRequests(fixture.transport).isEmpty })
    }

    // MARK: - Sync flow (B1, FLAG-7, M4)

    @Test
    func failedPullSkipsItemOnFirstFailureAndRequestsNext() async throws {
        let fixture = await makeFixture()

        let collector = StreamCollector<FileProcessingEvent>()
        _ = startCollecting(fixture.service.fileProcessingEvents, into: collector)
        await settleCollector()

        let failedItem = itemWithUidAndType(uidMost: 101, typeName: "fit_type_4")
        let pulledItem = itemWithUidAndType(uidMost: 102, typeName: "fit_type_32")

        // The watch lists two pullable files; only the first pull request
        // goes out (files are requested one at a time).
        await sendPacket(fixture, try itemListPacket(items: [failedItem, pulledItem]))
        #expect(await pullRequestUids(fixture) == [101])

        // B1: a rejected pull-item request skips the item on first failure —
        // no retry — and the next item is requested instead.
        await sendPacket(fixture, try pullItemResponsePacket(result: .noAvailableResources))
        #expect(await pullRequestUids(fixture) == [101, 102])
        #expect(await onBLEQueue(fixture.repository) { fixture.service.transferHandleToItem.isEmpty })
        #expect(!collector.values.contains { containsFailedEvent($0) })
    }

    @Test
    func failedPullOfLastItemDrainsWithSyncCompleteAndAllFilesProcessed() async throws {
        let fixture = await makeFixture()

        let collector = StreamCollector<FileProcessingEvent>()
        _ = startCollecting(fixture.service.fileProcessingEvents, into: collector)
        await settleCollector()

        let failedItem = itemWithUidAndType(uidMost: 101, typeName: "fit_type_4")
        await sendPacket(fixture, try itemListPacket(items: [failedItem]))

        // The single pull fails: the item is skipped (B1, no retry) and the
        // queue drains — the watch is told sync-complete and the pipeline
        // completion event fires (M4). The empty import phase runs its
        // completion sequence in its own task.
        await sendPacket(fixture, try pullItemResponsePacket(result: .noAvailableResources))
        #expect(await waitUntil { collector.values.contains { containsAllFilesProcessed($0) } })

        #expect(await pullRequestUids(fixture) == [101])
        #expect(
            await waitUntil {
                await onBLEQueue(fixture.repository) { systemEvents(fixture.transport).contains(.syncComplete) }
            }
        )
        #expect(collector.values.contains { containsAllFilesProcessed($0) })
    }

    @Test
    func newSyncSessionRequestsFilesFreshAfterFailedPull() async throws {
        let fixture = await makeFixture()

        let failedItem = itemWithUidAndType(uidMost: 101, typeName: "fit_type_4")

        // Session 1: the pull fails and the item is skipped.
        await sendPacket(fixture, try itemListPacket(items: [failedItem]))
        await sendPacket(fixture, try pullItemResponsePacket(result: .noAvailableResources))
        #expect(await pullRequestUids(fixture) == [101])

        // Session 2: a new sync starts; the file is requested fresh.
        await fixture.service.requestFileList()
        await sendPacket(fixture, try itemListPacket(items: [failedItem]))

        #expect(await pullRequestUids(fixture) == [101, 101])
        #expect(await currentValue(of: fixture.service.syncState) == .fileListReceived(1))
    }

    @Test
    func queueAdvancesOnlyAtIncomingPackets() async throws {
        let fixture = await makeFixture()

        let firstItem = itemWithUidAndType(uidMost: 101, typeName: "fit_type_32")
        let secondItem = itemWithUidAndType(uidMost: 102, typeName: "fit_type_32")
        await sendPacket(fixture, try itemListPacket(items: [firstItem, secondItem]))
        #expect(await pullRequestUids(fixture) == [101])

        await sendPacket(fixture, try pullItemResponsePacket(result: .success, transferHandle: 201))
        #expect(
            await onBLEQueue(fixture.repository) {
                fixture.service.transferHandleToItem[201]?.uid == firstItem.uid
            }
        )

        await fixture.service.completeTransferForTest(
            handle: 201, item: firstItem, data: Self.monitoringFitFile, success: true
        )

        // FLAG-7: the transfer-completion callback does not advance the
        // queue — the next pull request goes out only at the next incoming
        // GFDI packet.
        #expect(await pullRequestUids(fixture) == [101])

        await sendPacket(fixture, try itemAddedPacket(items: []))
        #expect(await pullRequestUids(fixture) == [101, 102])
    }

    @Test
    func drainAfterSuccessfulDownloadEmitsSyncCompleteAndAllFilesProcessed() async throws {
        let fixture = await makeFixture()

        let collector = StreamCollector<FileProcessingEvent>()
        _ = startCollecting(fixture.service.fileProcessingEvents, into: collector)
        await settleCollector()

        let item = itemWithUidAndType(uidMost: 101, typeName: "fit_type_32")
        await sendPacket(fixture, try itemListPacket(items: [item]))
        await sendPacket(fixture, try pullItemResponsePacket(result: .success, transferHandle: 201))
        #expect(
            await onBLEQueue(fixture.repository) {
                fixture.service.transferHandleToItem[201]?.uid == item.uid
            }
        )

        await fixture.service.completeTransferForTest(
            handle: 201, item: item, data: Self.monitoringFitFile, success: true
        )
        // Phase 1 records the download only: no mark-synced and no
        // completion before the drain.
        #expect(await onBLEQueue(fixture.repository) { modifyFlagsRequests(fixture.transport).isEmpty })
        #expect(!collector.values.contains { containsAllFilesProcessed($0) })

        // The next incoming packet runs the drain check: the queue is empty,
        // the import phase marks the file synced, and the watch is told
        // sync-complete before the pipeline completes (M4).
        await sendPacket(fixture, try itemAddedPacket(items: []))
        #expect(await waitUntil { collector.values.contains { containsAllFilesProcessed($0) } })

        #expect(
            await waitUntil {
                await onBLEQueue(fixture.repository) { systemEvents(fixture.transport).contains(.syncComplete) }
            }
        )
        #expect(await onBLEQueue(fixture.repository) { modifyFlagsRequests(fixture.transport).count } == 1)
        #expect(collector.values.contains { containsAllFilesProcessed($0) })
    }

    // MARK: - Sync start sequences (M2, M3, M5, B4, AC-1, M6.1)

    @Test
    func defaultSyncStartRequestsV2FileListDirectly() async {
        let fixture = await makeFixture()

        await fixture.service.requestFileList()

        // The phone button requests the battery status, then the V2 file
        // list request goes out directly; the legacy filter sequence is not
        // implemented (Gadgetbridge #6700: some firmwares freeze on it).
        #expect(await onBLEQueue(fixture.repository) { batteryStatusSmartCount(fixture.transport) } == 1)
        #expect(
            await onBLEQueue(fixture.repository) {
                writtenSmartMessages(fixture.transport).contains { smart in
                    smart.fileAccessService.hasItemListRequest
                }
            }
        )
        #expect(await onBLEQueue(fixture.repository) { filterMessageCount(fixture.transport) == 0 })
        #expect(await currentValue(of: fixture.service.syncState) == .requestingFileList)
    }

    @Test
    func watchButtonStartSendsNoBatteryRequest() async throws {
        let fixture = await makeFixture()

        // The watch sync button maps to Android's onFetchRecordedData(TYPE_ALL):
        // start with NO battery status request (M5), directly with the V2
        // file list (the legacy filter sequence is not implemented).
        await sendPacket(fixture, try syncButtonPacket())

        #expect(
            await onBLEQueue(fixture.repository) {
                writtenSmartMessages(fixture.transport).contains { smart in
                    smart.fileAccessService.hasItemListRequest
                }
            }
        )
        #expect(await onBLEQueue(fixture.repository) { filterMessageCount(fixture.transport) == 0 })
        #expect(
            await onBLEQueue(fixture.repository) {
                !writtenSmartMessages(fixture.transport).contains { smart in
                    smart.deviceStatusService.hasRemoteDeviceBatteryStatusRequest
                }
            }
        )
        #expect(await currentValue(of: fixture.service.syncState) == .requestingFileList)
    }

    @Test
    func gFDIReadySendsNoInitializationBurst() async {
        let fixture = await makeFixture(registerGFDI: false)

        await onBLEQueue(fixture.repository) { registerGFDIHandle(fixture.communicator) }

        // The GFDI-ready hook sends no init messages: the Android
        // completeInitialization burst correlates with the file list request
        // going unanswered on the test watch.
        #expect(await onBLEQueue(fixture.repository) { supportedFileTypesRequestCount(fixture.transport) } == 0)
        #expect(
            await onBLEQueue(fixture.repository) { !systemEvents(fixture.transport).contains(.syncReady) }
        )
        #expect(await onBLEQueue(fixture.repository) { batteryStatusSmartCount(fixture.transport) } == 0)
        #expect(await onBLEQueue(fixture.repository) { writtenEnvelopes(fixture.transport).isEmpty })
    }

    @Test
    func parkedPhoneButtonStartRunsOnGFDIReady() async throws {
        let fixture = await makeFixture(registerGFDI: false)

        // The sync button pressed before the GFDI service is registered:
        // the start is parked and nothing is sent (M3).
        await fixture.service.requestFileList()
        #expect(await onBLEQueue(fixture.repository) { writtenEnvelopes(fixture.transport).isEmpty })
        #expect(await currentValue(of: fixture.service.syncState) == .idle)

        // Once the GFDI service is registered, the initialization runs and
        // the parked start follows it.
        await onBLEQueue(fixture.repository) { registerGFDIHandle(fixture.communicator) }

        #expect(await onBLEQueue(fixture.repository) { supportedFileTypesRequestCount(fixture.transport) } == 0)
        #expect(
            await onBLEQueue(fixture.repository) { !systemEvents(fixture.transport).contains(.syncReady) }
        )
        #expect(await onBLEQueue(fixture.repository) { batteryStatusSmartCount(fixture.transport) } ==
            1) // parked start only
        #expect(
            await onBLEQueue(fixture.repository) {
                writtenSmartMessages(fixture.transport).contains { smart in
                    smart.fileAccessService.hasItemListRequest
                }
            }
        )
        #expect(await onBLEQueue(fixture.repository) { filterMessageCount(fixture.transport) == 0 })
        #expect(await currentValue(of: fixture.service.syncState) == .requestingFileList)
    }

    @Test
    func deviceInformationReplyCarriesInjectedIdentity() async throws {
        let fixture = await makeFixture()
        fixture.service.deviceInformationIdentity = (
            bluetoothName: "TestPhone", manufacturer: "TestMaker", device: "TestModel"
        )

        // M1: the device-information reply carries the real identity.
        await sendPacket(fixture, try deviceInformationPacket(maxPacketSize: 515))

        let replies = await onBLEQueue(fixture.repository) { deviceInformationReplies(fixture.transport) }
        #expect(replies.contains { reply in
            reply.bluetoothName == "TestPhone" && reply.manufacturer == "TestMaker" && reply.device == "TestModel"
        })
    }

    @Test
    func deviceInformationMaxPacketSizeIsForwardedToProtobufHandler() async throws {
        let fixture = await makeFixture()

        // M6.1 / FLAG-2: the advertised max packet size is forwarded
        // unconditionally; 23 yields a max chunk size of 3.
        await sendPacket(fixture, try deviceInformationPacket(maxPacketSize: 23))
        fixture.transport.writeDataUInt8VoidReceivedInvocations.removeAll()

        await fixture.service.requestFileList()

        // The battery status Smart serializes to 5 bytes, larger than the
        // forwarded chunk size of 3: every outgoing protobuf chunk carries
        // at most 3 bytes. The sync start sends the battery status and the
        // V2 file list request, so there is one first chunk per message.
        let chunks = await onBLEQueue(fixture.repository) { writtenProtobufChunks(fixture.transport) }
        #expect(!chunks.isEmpty)
        #expect(chunks.allSatisfy { $0.dataOffset == 0 })
        #expect(chunks.allSatisfy { $0.bytes.count == 3 })
        // The payloads are larger than the forwarded chunk size of 3: with
        // the default max chunk size of 375 they would never be chunked.
        #expect(chunks.allSatisfy { $0.totalLength > 3 })
    }

    // MARK: - HealthKit export

    @Test
    func sendsCompletionEventWhenHealthKitRepositoryIsNil() async throws {
        // Without a HealthKit repository every parsed file still completes
        // so the sync pipeline can advance.
        let events = try await downloadAndCollectEvents(named: "fit_type_68", data: Self.emptyFitFile)

        #expect(events.contains { containsCompletionEvent($0) })
        #expect(!events.contains { containsFailedEvent($0) })
    }

    @Test
    func exportsHrvSamplesForHrvFile() async throws {
        let healthKit = HealthKitRepositoryMock()
        let events = try await downloadAndCollectEvents(
            named: "fit_type_68",
            data: Self.hrvFitFile,
            healthKit: healthKit
        )

        #expect(healthKit.exportHrvSampleSampleExportedHrvSampleVoidCallsCount == 2)
        #expect(events.contains { containsCompletionEvent($0) })
        #expect(!events.contains { containsFailedEvent($0) })
    }

    @Test
    func exportsWeightSamplesForWeightFile() async throws {
        let healthKit = HealthKitRepositoryMock()
        let events = try await downloadAndCollectEvents(
            named: "fit_type_9",
            data: Self.weightFitFile,
            healthKit: healthKit
        )

        #expect(healthKit.exportWeightSampleSampleExportedWeightSampleVoidCallsCount == 1)
        #expect(events.contains { containsCompletionEvent($0) })
        #expect(!events.contains { containsFailedEvent($0) })
    }

    @Test
    func doesNotExportBloodPressureSamplesForBloodPressureFile() async throws {
        // Blood pressure export is dropped: the file still completes, but no
        // HealthKit export call is made for its samples.
        let healthKit = HealthKitRepositoryMock()
        let events = try await downloadAndCollectEvents(
            named: "fit_type_14",
            data: Self.bloodPressureFitFile,
            healthKit: healthKit
        )

        #expect(healthKit.exportWeightSampleSampleExportedWeightSampleVoidCallsCount == 0)
        #expect(healthKit.exportHrvSampleSampleExportedHrvSampleVoidCallsCount == 0)
        #expect(healthKit.activitySampleExportCallsCount == 0)
        #expect(events.contains { containsCompletionEvent($0) })
        #expect(!events.contains { containsFailedEvent($0) })
    }

    @Test
    func sendsCompletionEventForMonitoringFileWithoutSamples() async throws {
        let healthKit = HealthKitRepositoryMock()
        let events = try await downloadAndCollectEvents(
            named: "fit_type_32",
            data: Self.emptyFitFile,
            healthKit: healthKit
        )

        #expect(events.contains { containsCompletionEvent($0) })
        #expect(healthKit.activitySampleExportCallsCount == 0)
    }

    @Test
    func sendsCompletionEventAfterSuccessfulHealthKitExport() async throws {
        let healthKit = HealthKitRepositoryMock()
        let events = try await downloadAndCollectEvents(
            named: "fit_type_32",
            data: Self.monitoringFitFile,
            healthKit: healthKit
        )

        #expect(healthKit.activitySampleExportCallsCount == 1)
        #expect(events.contains { containsCompletionEvent($0) })
        #expect(!events.contains { containsFailedEvent($0) })
    }

    @Test
    func sendsCompletionEventForFileWithoutTypedParser() async throws {
        // Workout files have no typed parser; the bytes are discarded after
        // the item is marked synced, which still counts as processed.
        let events = try await downloadAndCollectEvents(named: "fit_type_5", data: Self.emptyFitFile)

        #expect(events.contains { containsCompletionEvent($0) })
        #expect(!events.contains { containsFailedEvent($0) })
    }

    @Test
    func sendsCompletionEventForUnknownFileType() async throws {
        let events = try await downloadAndCollectEvents(named: "NOT_A_KNOWN_TYPE", data: Self.emptyFitFile)

        #expect(events.contains { containsCompletionEvent($0) })
        #expect(!events.contains { containsFailedEvent($0) })
    }

    // MARK: - Graceful stop

    @Test
    func stopMidDownloadLeavesInflightFileUnsyncedAndEndsIdle() async throws {
        let fixture = await makeFixture()

        let collector = StreamCollector<FileProcessingEvent>()
        _ = startCollecting(fixture.service.fileProcessingEvents, into: collector)
        await settleCollector()

        let firstItem = itemWithUidAndType(uidMost: 101, typeName: "fit_type_32")
        let queuedItem = itemWithUidAndType(uidMost: 102, typeName: "fit_type_32")
        await sendPacket(fixture, try itemListPacket(items: [firstItem, queuedItem]))
        #expect(await pullRequestUids(fixture) == [101])

        // The pull response pairs the transfer with the in-flight item.
        await sendPacket(fixture, try pullItemResponsePacket(result: .success, transferHandle: 201))
        #expect(
            await onBLEQueue(fixture.repository) {
                fixture.service.transferHandleToItem[201]?.uid == firstItem.uid
            }
        )

        // The user stops mid-download: the queued item is dropped.
        await fixture.service.requestStopSync()

        // The in-flight transfer runs to completion and its item is
        // recorded; the stop skips the import phase, so the item is NOT
        // marked synced and is pulled again in the next session. No queued
        // item's pull request goes out after the stop.
        await fixture.service.completeTransferForTest(
            handle: 201, item: firstItem, data: Self.monitoringFitFile, success: true
        )
        #expect(await onBLEQueue(fixture.repository) { modifyFlagsRequests(fixture.transport).isEmpty })
        #expect(await pullRequestUids(fixture) == [101])

        // The next incoming packet drains the stopped session: sync-complete
        // to the watch and the session ends idle, without the completion
        // event.
        await sendPacket(fixture, try itemAddedPacket(items: []))

        #expect(
            await waitUntil {
                await onBLEQueue(fixture.repository) { systemEvents(fixture.transport).contains(.syncComplete) }
            }
        )
        #expect(await currentValue(of: fixture.service.syncState) == .idle)
        #expect(!collector.values.contains { containsAllFilesProcessed($0) })
    }

    @Test
    func stopMidFileListDropsQueuedItemsSendsNoNewPullAndEndsIdle() async throws {
        let fixture = await makeFixture()

        let states = StreamCollector<GarminSyncState>()
        _ = startCollecting(fixture.service.syncState, into: states)
        #expect(await waitUntil { states.count >= 1 })
        let events = StreamCollector<FileProcessingEvent>()
        _ = startCollecting(fixture.service.fileProcessingEvents, into: events)
        await settleCollector()

        let firstItem = itemWithUidAndType(uidMost: 101, typeName: "fit_type_32")
        let queuedItem = itemWithUidAndType(uidMost: 102, typeName: "fit_type_32")
        await sendPacket(fixture, try itemListPacket(items: [firstItem, queuedItem]))
        #expect(await pullRequestUids(fixture) == [101])

        // The user stops while the file list phase is still delivering.
        await fixture.service.requestStopSync()

        // The outstanding pull fails; the stopped session must not request
        // the queued item and must end idle at the drain.
        await sendPacket(fixture, try pullItemResponsePacket(result: .noAvailableResources))

        #expect(await pullRequestUids(fixture) == [101])
        #expect(
            await waitUntil {
                await onBLEQueue(fixture.repository) { systemEvents(fixture.transport).contains(.syncComplete) }
            }
        )
        #expect(await currentValue(of: fixture.service.syncState) == .idle)
        #expect(await waitUntil { states.values.last == .idle })
        #expect(!states.values.contains { state in
            if case .failed = state { return true }
            return false
        })
        #expect(!events.values.contains { containsAllFilesProcessed($0) })
    }

    @Test
    func paginationPageAfterStopSendsNoFileListReceivedAndNoPull() async throws {
        let fixture = await makeFixture()

        let states = StreamCollector<GarminSyncState>()
        _ = startCollecting(fixture.service.syncState, into: states)
        #expect(await waitUntil { states.count >= 1 })

        let item = itemWithUidAndType(uidMost: 101, typeName: "fit_type_32")
        await sendPacket(fixture, try itemListPacket(items: [item]))
        #expect(await pullRequestUids(fixture) == [101])

        await fixture.service.requestStopSync()
        let stateCountAtStop = states.count

        // A pagination page arriving after the stop: no .fileListReceived
        // state, no new pull request, and the discovered list does not grow.
        await sendPacket(fixture, try itemListPacket(items: [
            itemWithUidAndType(uidMost: 103, typeName: "fit_type_32"),
        ]))
        await settleCollector()

        #expect(states.count == stateCountAtStop)
        #expect(await pullRequestUids(fixture) == [101])
        #expect((await currentValue(of: fixture.service.discoveredFiles))?.count == 1)
    }

    @Test
    func requestStopSyncWithoutActiveSessionIsNoOp() async throws {
        let fixture = await makeFixture()

        await fixture.service.requestStopSync()

        // No session is active: no state changes and nothing is sent.
        #expect(await currentValue(of: fixture.service.syncState) == .idle)
        #expect(await onBLEQueue(fixture.repository) { writtenEnvelopes(fixture.transport).isEmpty })

        // The stop did not leak into later traffic: a file list response
        // still reports and pulls normally.
        await sendPacket(fixture, try itemListPacket(items: [
            itemWithUidAndType(uidMost: 101, typeName: "fit_type_32"),
        ]))
        #expect(await currentValue(of: fixture.service.syncState) == .fileListReceived(1))
        #expect(await pullRequestUids(fixture) == [101])
    }

    @Test
    func requestStopSyncAfterCompletedSessionIsNoOp() async throws {
        let fixture = await makeFixture()

        // Complete a session normally: the single pull fails, the queue
        // drains, and the session completes. The empty import phase runs its
        // completion sequence in its own task.
        await sendPacket(fixture, try itemListPacket(items: [
            itemWithUidAndType(uidMost: 101, typeName: "fit_type_32"),
        ]))
        await sendPacket(fixture, try pullItemResponsePacket(result: .noAvailableResources))
        #expect(
            await waitUntil {
                await onBLEQueue(fixture.repository) { systemEvents(fixture.transport).contains(.syncComplete) }
            }
        )
        #expect(await currentValue(of: fixture.service.syncState) == .fileListReceived(1))

        // The session is over: the stop changes nothing.
        let envelopesAtStop = await onBLEQueue(fixture.repository) { writtenEnvelopes(fixture.transport).count }
        await fixture.service.requestStopSync()

        #expect(
            await onBLEQueue(fixture.repository) { writtenEnvelopes(fixture.transport).count } == envelopesAtStop
        )
        #expect(await currentValue(of: fixture.service.syncState) == .fileListReceived(1))
    }

    @Test
    func cleanRestartAfterStopRequestsFilesFresh() async throws {
        let fixture = await makeFixture()
        let item = itemWithUidAndType(uidMost: 101, typeName: "fit_type_32")

        // Session 1: stopped mid-download, ends idle.
        await sendPacket(fixture, try itemListPacket(items: [item]))
        await sendPacket(fixture, try pullItemResponsePacket(result: .success, transferHandle: 201))
        await fixture.service.requestStopSync()
        await fixture.service.completeTransferForTest(
            handle: 201, item: item, data: Self.monitoringFitFile, success: true
        )
        await sendPacket(fixture, try itemAddedPacket(items: []))
        #expect(await currentValue(of: fixture.service.syncState) == .idle)

        // Session 2: a new sync requests the file fresh.
        await fixture.service.requestFileList()
        await sendPacket(fixture, try itemListPacket(items: [item]))

        #expect(await pullRequestUids(fixture) == [101, 101])
        #expect(await currentValue(of: fixture.service.syncState) == .fileListReceived(1))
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

    // MARK: - Queue-driven fixture

    private struct SyncFixture {
        let transport: CommunicatorTransportMock
        let repository: BLEGarminRepository
        let communicator: CommunicatorV2
        let service: GarminFileSyncService
    }

    /// Builds the queue-driven fixture: a repository with a real BLE
    /// delegate queue (commands and packet processing hop onto it), a
    /// communicator over the transport mock, and the sync service. The
    /// central's initial state callback is awaited first so a spontaneous
    /// non-connected state cannot clear the communicator wired below.
    private func makeFixture(registerGFDI: Bool = true, wiresCommunicator: Bool = true) async -> SyncFixture {
        let transport = CommunicatorTransportMock()
        let repository = BLEGarminRepository()
        // The test simulator's CoreBluetooth XPC connection is invalid and
        // delivers spurious central state callbacks; each non-connected
        // state clears the repository's communicator. The fixtures drive
        // packets through the communicator directly, so the central's
        // delegate is silenced to keep the wired communicator stable.
        repository.central?.delegate = nil
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        if wiresCommunicator {
            repository.communicator = communicator
        }
        let service = GarminFileSyncService(bleRepository: repository)
        if registerGFDI {
            await onBLEQueue(repository) { registerGFDIHandle(communicator) }
            transport.writeDataUInt8VoidReceivedInvocations.removeAll()
        }
        return SyncFixture(transport: transport, repository: repository, communicator: communicator, service: service)
    }

    /// Runs `work` on the repository's BLE delegate queue — the confinement
    /// domain for the engine — and returns its result, so queue-confined
    /// state and the transport mock are only ever touched on that queue.
    private func onBLEQueue<T: Sendable>(_ repository: BLEGarminRepository, _ work: @escaping () -> T) async -> T {
        guard let queue = repository.central?.delegateQueue else { return work() }
        return await withCheckedContinuation { continuation in
            queue.async(execute: DispatchWorkItem {
                continuation.resume(returning: work())
            })
        }
    }

    /// Delivers a GFDI packet to the service on the BLE delegate queue, the
    /// way the central's delegate callback arrives in production.
    private func sendPacket(_ fixture: SyncFixture, _ packet: [UInt8]) async {
        await onBLEQueue(fixture.repository) { fixture.service.handleGFIDPacket(packet) }
    }

    /// Drives the pull-item-response packet that pairs `handle` with `item`
    /// through the packet flow, so the queue-confined mapping is populated
    /// exactly as in production.
    private func pairTransfer(
        _ fixture: SyncFixture,
        handle: UInt32,
        item: GDI_Proto_FileAccess_ItemReference,
        expectsPairing: Bool = true
    ) async throws {
        await sendPacket(fixture, try itemListPacket(items: [item]))
        await sendPacket(fixture, try pullItemResponsePacket(result: .success, transferHandle: handle))
        if expectsPairing {
            #expect(
                await onBLEQueue(fixture.repository) {
                    fixture.service.transferHandleToItem[handle]?.uid == item.uid
                }
            )
        }
    }

    /// The passthrough event streams have no replay: give the collector task
    /// a moment to register its subscription before the first driven
    /// action can yield an event.
    private func settleCollector() async {
        try? await Task.sleep(for: .milliseconds(100))
    }

    /// Downloads one item through the full two-phase flow — the transfer
    /// completion, the drain, and the import phase — and collects the
    /// emitted file processing events.
    private func downloadAndCollectEvents(
        named typeName: String,
        data: [UInt8],
        healthKit: (any HealthKitRepository)? = nil
    ) async throws -> [FileProcessingEvent] {
        let fixture = await makeFixture()
        if let healthKit {
            fixture.service.healthKitRepository = healthKit
        }
        let collector = StreamCollector<FileProcessingEvent>()
        _ = startCollecting(fixture.service.fileProcessingEvents, into: collector)
        await settleCollector()
        let handle: UInt32 = 42
        let item = itemWithGdxmlString(typeName)
        // Drive the file-list and pull-response packets exactly as the
        // watch would. Non-pullable items (unknown or non-pulled types)
        // are never paired by the packet flow; completeTransferForTest
        // injects the item mapping below either way.
        await sendPacket(fixture, try itemListPacket(items: [item]))
        await sendPacket(fixture, try pullItemResponsePacket(result: .success, transferHandle: handle))
        await fixture.service.completeTransferForTest(handle: handle, item: item, data: data, success: true)
        // The import phase runs its completion sequence in its own task.
        #expect(await waitUntil { collector.values.contains { containsAllFilesProcessed($0) } })
        return collector.values
    }

    // MARK: - Packet builders

    private func itemWithGdxmlString(_ typeName: String) -> GDI_Proto_FileAccess_ItemReference {
        var item = GDI_Proto_FileAccess_ItemReference()
        var dataType = GDI_Proto_FileAccess_DataType()
        dataType.gdxmlString = typeName
        item.dataType = dataType
        return item
    }

    private func itemWithUidAndType(uidMost: UInt64, typeName: String) -> GDI_Proto_FileAccess_ItemReference {
        var item = itemWithGdxmlString(typeName)
        var uid = GDI_Proto_DataTypes_UUID()
        uid.mostSignificant = uidMost
        uid.leastSignificant = 1
        item.uid = uid
        return item
    }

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
        dataType.format = .dataXfer
        dataType.gdxmlStringKey = key
        if let gdxmlString {
            dataType.gdxmlString = gdxmlString
        }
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
    /// returns the parsed Smart payloads in write order. Outgoing messages
    /// are ProtobufMessage-wrapped envelopes (protobufRequest or
    /// protobufResponse); chunked payloads cannot be parsed as a complete
    /// Smart and are skipped.
    private func writtenSmartMessages(_ transport: CommunicatorTransportMock) -> [GDI_Proto_Smart_Smart] {
        var messages: [GDI_Proto_Smart_Smart] = []
        for chunk in writtenProtobufChunks(transport)
            where chunk.dataOffset == 0 && chunk.totalLength == UInt32(chunk.bytes.count)
        {
            guard let smart = try? GDI_Proto_Smart_Smart(serializedData: Foundation.Data(chunk.bytes)) else { continue }
            messages.append(smart)
        }
        return messages
    }

    private func pullRequestUids(_ fixture: SyncFixture) async -> [UInt64] {
        await onBLEQueue(fixture.repository) {
            writtenSmartMessages(fixture.transport).compactMap { smart in
                guard smart.fileAccessService.hasPullItemRequest else { return nil }
                return smart.fileAccessService.pullItemRequest.item.uid.mostSignificant
            }
        }
    }

    private func modifyFlagsRequests(_ transport: CommunicatorTransportMock)
        -> [GDI_Proto_FileAccess_ModifyFlagsRequest]
    {
        writtenSmartMessages(transport).compactMap { smart in
            guard smart.fileAccessService.hasModifyFlagsRequest else { return nil }
            return smart.fileAccessService.modifyFlagsRequest
        }
    }

    private func systemEvents(_ transport: CommunicatorTransportMock) -> [SystemEventType] {
        writtenEnvelopes(transport).compactMap { envelope in
            guard envelope.messageType == GarminMessageId.systemEvent.rawValue else { return nil }
            // The system-event payload echoes the message id (2 bytes)
            // before the event-type byte.
            guard envelope.body.count >= 3 else { return nil }
            return SystemEventType(rawValue: envelope.body[2])
        }
    }

    private func batteryStatusSmartCount(_ transport: CommunicatorTransportMock) -> Int {
        writtenSmartMessages(transport).filter { smart in
            smart.deviceStatusService.hasRemoteDeviceBatteryStatusRequest
        }.count
    }

    private func supportedFileTypesRequestCount(_ transport: CommunicatorTransportMock) -> Int {
        writtenEnvelopes(transport).filter {
            $0.messageType == GarminMessageId.supportedFileTypesRequest.rawValue
        }.count
    }

    /// The legacy filter sequence (a standalone GFDI Filter message) is
    /// not implemented; the V2 file list request carries its flag
    /// exclusions inline instead.
    private func filterMessageCount(_ transport: CommunicatorTransportMock) -> Int {
        writtenEnvelopes(transport).filter {
            $0.messageType == GarminMessageId.filter.rawValue
        }.count
    }

    private func deviceInformationReplies(_ transport: CommunicatorTransportMock)
        -> [(bluetoothName: String, manufacturer: String, device: String)]
    {
        writtenEnvelopes(transport).compactMap { envelope in
            guard envelope.messageType == GarminMessageId.response.rawValue else { return nil }
            var reader = MessageReader(envelope.body)
            // Reply layout: echoed message id, status byte, protocol, product,
            // unit, software and max-packet fields, then the identity strings.
            guard
                (try? reader.readShort()) != nil, (try? reader.readByte()) != nil,
                (try? reader.readShort()) != nil, (try? reader.readShort()) != nil,
                (try? reader.readInt()) != nil, (try? reader.readShort()) != nil,
                (try? reader.readShort()) != nil else { return nil }
            guard
                let bluetoothName = try? reader.readString(),
                let manufacturer = try? reader.readString(),
                let device = try? reader.readString() else { return nil }
            return (bluetoothName, manufacturer, device)
        }
    }

    private func writtenProtobufChunks(_ transport: CommunicatorTransportMock)
        -> [(dataOffset: UInt32, totalLength: UInt32, bytes: [UInt8])]
    {
        writtenEnvelopes(transport).compactMap { envelope in
            guard
                envelope.messageType == GarminMessageId.protobufRequest.rawValue
                || envelope.messageType == GarminMessageId.protobufResponse.rawValue,
                let id = GarminMessageId(rawValue: envelope.messageType) else { return nil }
            var reader = MessageReader(envelope.body)
            guard let message = try? ProtobufMessage.parseIncoming(&reader, garminMessage: id) else {
                return nil
            }
            return (message.dataOffset, message.totalProtobufLength, message.messageBytes)
        }
    }

    // MARK: - Event predicates

    private func containsCompletionEvent(_ event: FileProcessingEvent) -> Bool {
        if case .allFilesProcessed = event { return true }
        return false
    }

    private func containsFailedEvent(_ event: FileProcessingEvent) -> Bool {
        if case .failed = event { return true }
        return false
    }

    private func containsAllFilesProcessed(_ event: FileProcessingEvent) -> Bool {
        containsCompletionEvent(event)
    }
}

/// Registers the GFDI service handle on the communicator so outgoing
/// messages actually reach the transport mock. Triggers the GFDI-ready
/// initialization. Free function so the fixture can call it on the BLE
/// delegate queue.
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
