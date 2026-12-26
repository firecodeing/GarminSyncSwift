/*  Copyright (C) 2025-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import GarminCore
import GarminProtobuf
import Testing

@Suite("File sync service handler")
struct FileSyncServiceHandlerTests {
    @Test
    func requestFileListExcludesAndGetsSyncedFlags() {
        let handler = FileSyncServiceHandler()
        let smart = handler.requestFileList()

        #expect(smart.hasFileAccessService)
        let service = smart.fileAccessService
        #expect(service.hasItemListRequest)
        let request = service.itemListRequest
        #expect(request.excludeAllFlags.count == 1)
        #expect(request.getFlags.count == 1)
        #expect(request.excludeAllFlags[0].mostSignificant == FileSyncServiceHandler.flagsSynced)
        #expect(request.excludeAllFlags[0].leastSignificant == FileSyncServiceHandler.flagsSynced)
        #expect(request.getFlags[0].mostSignificant == FileSyncServiceHandler.flagsSynced)
        #expect(request.getFlags[0].leastSignificant == FileSyncServiceHandler.flagsSynced)
        #expect(!request.hasSessionID)
        #expect(!request.hasTransactionID)
    }

    @Test
    func itemListResponseSetsNextPageTransactionId() {
        let handler = FileSyncServiceHandler()
        var response = GDI_Proto_FileAccess_ItemListResponse()
        response.status = .success
        response.nextTransactionID = 7

        var service = GDI_Proto_FileAccess_Service()
        service.itemListResponse = response
        let replies = handler.handle(service)

        #expect(replies.isEmpty)

        let request = handler.requestFileList().fileAccessService.itemListRequest
        #expect(request.hasTransactionID)
        #expect(request.transactionID == 7)
        #expect(!request.hasSessionID)
    }

    @Test
    func itemListResponseWithCursorContinuesPaginationImmediately() {
        let handler = FileSyncServiceHandler()
        var response = GDI_Proto_FileAccess_ItemListResponse()
        response.status = .success
        response.sessionID = 99

        // Android sends the continuation as a side-effect request while the
        // page is elaborated, not as a returned reply.
        var continuation: GDI_Proto_FileAccess_Service?
        handler.onContinueFileList = { continuation = $0 }

        var service = GDI_Proto_FileAccess_Service()
        service.itemListResponse = response
        let replies = handler.handle(service)

        #expect(replies.isEmpty)
        #expect(continuation?.hasItemListRequest ?? false)
        #expect(continuation?.itemListRequest.hasSessionID ?? false)
        #expect(continuation?.itemListRequest.sessionID == 99)
        #expect(!(continuation?.itemListRequest.hasTransactionID ?? true))

        let request = handler.requestFileList().fileAccessService.itemListRequest
        #expect(request.hasSessionID)
        #expect(request.sessionID == 99)
        #expect(!request.hasTransactionID)
    }

    @Test
    func itemListResponseQueuesPullableFilesAndResolvesNamesByStringKey() {
        let handler = FileSyncServiceHandler()
        var response = GDI_Proto_FileAccess_ItemListResponse()
        response.status = .success
        response.items = [
            makeItem(uidMost: 1, gdxmlString: "FIT_TYPE_4", gdxmlStringKey: 4),
            makeItem(uidMost: 2, gdxmlStringKey: 4),
            makeItem(uidMost: 3, gdxmlString: "FIT_TYPE_2", gdxmlStringKey: 2),
            makeItem(uidMost: 4, gdxmlString: "BLELogs", gdxmlStringKey: 10),
        ]

        var service = GDI_Proto_FileAccess_Service()
        service.itemListResponse = response
        _ = handler.handle(service)

        // FIT_TYPE_2 (settings) is pulled: the sync downloads it for the
        // settings parser, so all three resolvable items queue.
        #expect(handler.pendingDownloads.count == 3)
        #expect(handler.pendingDownloads[0].uid.mostSignificant == 1)
        #expect(handler.pendingDownloads[0].dataType.gdxmlString == "FIT_TYPE_4")
        #expect(handler.pendingDownloads[1].uid.mostSignificant == 2)
        #expect(handler.pendingDownloads[1].dataType.gdxmlString == "FIT_TYPE_4")
        #expect(handler.pendingDownloads[2].uid.mostSignificant == 3)
        #expect(handler.pendingDownloads[2].dataType.gdxmlString == "FIT_TYPE_2")
    }

    @Test
    func itemListResponseSkipsFilesWithoutTypeInformation() {
        let handler = FileSyncServiceHandler()
        var response = GDI_Proto_FileAccess_ItemListResponse()
        response.status = .success
        response.items = [
            makeItem(uidMost: 1, gdxmlString: "FIT_TYPE_4"),
            makeItem(uidMost: 2),
        ]

        var service = GDI_Proto_FileAccess_Service()
        service.itemListResponse = response
        _ = handler.handle(service)

        #expect(handler.pendingDownloads.count == 1)
        #expect(handler.pendingDownloads[0].uid.mostSignificant == 1)
    }

    @Test
    func itemListResponseQueuesParseableTypesAndSkipsRecords() {
        let handler = FileSyncServiceHandler()
        var response = GDI_Proto_FileAccess_ItemListResponse()
        response.status = .success
        response.items = [
            makeItem(uidMost: 1, gdxmlString: "FIT_TYPE_49"),
            makeItem(uidMost: 2, gdxmlString: "FIT_TYPE_20"),
            makeItem(uidMost: 3, gdxmlString: "FIT_TYPE_10"),
            makeItem(uidMost: 4, gdxmlString: "FIT_TYPE_14"),
            makeItem(uidMost: 5, gdxmlString: "FIT_TYPE_29"),
        ]

        var service = GDI_Proto_FileAccess_Service()
        service.itemListResponse = response
        _ = handler.handle(service)

        // Sleep (49), summary (20), totals (10), and blood pressure (14)
        // are parsed by the app, so the sync downloads them; records (29)
        // has no parser and stays excluded from the pull allowlist.
        #expect(handler.pendingDownloads.count == 4)
        #expect(handler.pendingDownloads.map(\.uid.mostSignificant) == [1, 2, 3, 4])
    }

    @Test
    func pullAllowlistCoversParseableTypesButNotRecords() {
        #expect(GarminFileType.sleep.pull)
        #expect(GarminFileType.summary.pull)
        #expect(GarminFileType.totals.pull)
        #expect(GarminFileType.bloodPressure.pull)
        #expect(!GarminFileType.records.pull)
    }

    @Test
    func itemAddedNotificationQueuesPullableFiles() {
        let handler = FileSyncServiceHandler()
        var notification = GDI_Proto_FileAccess_ItemAddedNotification()
        notification.items = [
            makeItem(uidMost: 5, gdxmlString: "FIT_TYPE_4"),
            makeItem(uidMost: 6),
        ]

        var service = GDI_Proto_FileAccess_Service()
        service.itemAddedNotification = notification
        _ = handler.handle(service)

        #expect(handler.pendingDownloads.count == 1)
        #expect(handler.pendingDownloads[0].uid.mostSignificant == 5)
    }

    @Test
    func fetchUnknownFilesQueuesUnknownTypesWithGeneratedNames() {
        let handler = FileSyncServiceHandler(fetchUnknownFiles: true)
        var response = GDI_Proto_FileAccess_ItemListResponse()
        response.status = .success
        response.items = [
            makeItem(uidMost: 1, gdxmlStringKey: 3, format: .gdxmlFullFile),
            makeItem(uidMost: 2, gdxmlStringKey: 42, format: .gdxmlDataType),
            makeItem(uidMost: 3, gdxmlString: "BLELogs", gdxmlStringKey: 10),
        ]

        var service = GDI_Proto_FileAccess_Service()
        service.itemListResponse = response
        _ = handler.handle(service)

        #expect(handler.pendingDownloads.count == 3)
        #expect(handler.pendingDownloads[0].dataType.gdxmlString == "DEVICE_XML")
        #expect(handler.pendingDownloads[1].dataType.gdxmlString == "TYPE_42")
        #expect(handler.pendingDownloads[2].dataType.gdxmlString == "BLELogs")
    }

    @Test
    func pullItemResponseSuccessRecordsTransferHandle() {
        let handler = FileSyncServiceHandler()
        var response = GDI_Proto_FileAccess_PullItemDataResponse()
        response.result = .success
        response.transferHandle = 42

        var service = GDI_Proto_FileAccess_Service()
        service.pullItemResponse = response
        _ = handler.handle(service)

        #expect(handler.awaitingTransferHandles == [42])
        #expect(handler.downloadedEvents.isEmpty)
    }

    @Test
    func pullItemResponseFailureSignalsDownloadedEventWithoutItem() {
        let handler = FileSyncServiceHandler()
        var response = GDI_Proto_FileAccess_PullItemDataResponse()
        response.result = .noAvailableResources

        var service = GDI_Proto_FileAccess_Service()
        service.pullItemResponse = response
        _ = handler.handle(service)

        #expect(handler.awaitingTransferHandles.isEmpty)
        #expect(handler.downloadedEvents == [FileV2DownloadedEvent(item: nil, success: false)])
    }

    @Test
    func pullItemResponseFailureSignalsDownloadedEventWithRequestedItem() {
        let handler = FileSyncServiceHandler()
        let item = makeItem(uidMost: 7, uidLeast: 8, gdxmlString: "FIT_TYPE_4")
        _ = handler.requestFile(item)

        var response = GDI_Proto_FileAccess_PullItemDataResponse()
        response.result = .noAvailableResources

        var service = GDI_Proto_FileAccess_Service()
        service.pullItemResponse = response
        _ = handler.handle(service)

        #expect(handler.awaitingTransferHandles.isEmpty)
        #expect(handler.downloadedEvents == [FileV2DownloadedEvent(item: item, success: false)])
    }

    @Test
    func pullItemResponsesPopPendingRequestsInOrder() {
        let handler = FileSyncServiceHandler()
        let firstItem = makeItem(uidMost: 1, uidLeast: 1, gdxmlString: "FIT_TYPE_4")
        let secondItem = makeItem(uidMost: 2, uidLeast: 2, gdxmlString: "FIT_TYPE_4")
        _ = handler.requestFile(firstItem)
        _ = handler.requestFile(secondItem)

        var successResponse = GDI_Proto_FileAccess_PullItemDataResponse()
        successResponse.result = .success
        successResponse.transferHandle = 42
        var successService = GDI_Proto_FileAccess_Service()
        successService.pullItemResponse = successResponse
        _ = handler.handle(successService)

        #expect(handler.awaitingTransferHandles == [42])
        #expect(handler.downloadedEvents.isEmpty)

        // The success response popped the first request, so this failure
        // belongs to the second item.
        var failureResponse = GDI_Proto_FileAccess_PullItemDataResponse()
        failureResponse.result = .noAvailableResources
        var failureService = GDI_Proto_FileAccess_Service()
        failureService.pullItemResponse = failureResponse
        _ = handler.handle(failureService)

        #expect(handler.downloadedEvents == [FileV2DownloadedEvent(item: secondItem, success: false)])
    }

    @Test
    func resetPaginationClearsRecordedDownloadedEvents() {
        let handler = FileSyncServiceHandler()
        let item = makeItem(uidMost: 7, uidLeast: 8, gdxmlString: "FIT_TYPE_4")
        _ = handler.requestFile(item)

        var response = GDI_Proto_FileAccess_PullItemDataResponse()
        response.result = .noAvailableResources
        var service = GDI_Proto_FileAccess_Service()
        service.pullItemResponse = response
        _ = handler.handle(service)

        #expect(handler.downloadedEvents == [FileV2DownloadedEvent(item: item, success: false)])

        handler.resetPagination()

        // A new sync session must not replay the previous session's failures.
        #expect(handler.downloadedEvents.isEmpty)
    }

    @Test
    func transferStatusRequestRepliesWithNextTransferPriority() {
        let handler = FileSyncServiceHandler()
        var service = GDI_Proto_FileAccess_Service()
        service.transferStatusRequest = GDI_Proto_FileAccess_TransferStatusRequest()

        let replies = handler.handle(service)

        #expect(replies.count == 1)
        #expect(replies[0].hasTransferStatusResponse)
        #expect(replies[0].transferStatusResponse.nextTransferPriority == 1)
    }

    @Test
    func syncButtonNotificationInvokesCallback() {
        let handler = FileSyncServiceHandler()
        var callbackCount = 0
        handler.onSyncButtonPressed = { callbackCount += 1 }
        var service = GDI_Proto_FileAccess_Service()
        service.syncButtonNotification = GDI_Proto_FileAccess_SyncButtonNotification()

        let replies = handler.handle(service)

        #expect(replies.isEmpty)
        #expect(callbackCount == 1)
    }

    @Test
    func modifyFlagsAndItemUpdatedAndResourceNotificationsNeedNoReply() {
        let handler = FileSyncServiceHandler()

        var modifyFlags = GDI_Proto_FileAccess_Service()
        modifyFlags.modifyFlagsResponse = GDI_Proto_FileAccess_ModifyFlagsResponse()
        var itemUpdated = GDI_Proto_FileAccess_Service()
        itemUpdated.itemUpdatedNotification = GDI_Proto_FileAccess_ItemUpdatedNotification()
        var resourceUpdate = GDI_Proto_FileAccess_Service()
        resourceUpdate.resourceUpdateNotification = GDI_Proto_FileAccess_ResourceUpdateNotification()

        #expect(handler.handle(modifyFlags).isEmpty)
        #expect(handler.handle(itemUpdated).isEmpty)
        #expect(handler.handle(resourceUpdate).isEmpty)
    }

    @Test
    func emptyServiceNeedsNoReply() {
        let handler = FileSyncServiceHandler()
        #expect(handler.handle(GDI_Proto_FileAccess_Service()).isEmpty)
    }

    @Test
    func requestFileBuildsPullRequestWithPipeTransport() {
        let handler = FileSyncServiceHandler()
        let item = makeItem(uidMost: 7, uidLeast: 8, gdxmlString: "FIT_TYPE_4")

        let service = handler.requestFile(item)

        #expect(service.hasPullItemRequest)
        let pullRequest = service.pullItemRequest
        #expect(pullRequest.item.uid.mostSignificant == 7)
        #expect(pullRequest.item.uid.leastSignificant == 8)
        #expect(pullRequest.priority == 24)
        #expect(pullRequest.supportedTransports == [.multilinkTransportPipe])
        #expect(pullRequest.offset == 0)
        #expect(pullRequest.requestedCompressionWindow == 15)
    }

    @Test
    func markSyncedSetsSyncedFlagForKnownPullableFile() {
        let handler = FileSyncServiceHandler()
        let item = makeItem(uidMost: 9, uidLeast: 10, gdxmlString: "FIT_TYPE_4")

        guard let service = handler.markSynced(item) else {
            Issue.record("expected a markSynced request")
            return
        }

        #expect(service.hasModifyFlagsRequest)
        let request = service.modifyFlagsRequest
        #expect(request.uid.mostSignificant == 9)
        #expect(request.uid.leastSignificant == 10)
        #expect(request.setFlags.count == 1)
        #expect(request.setFlags[0].mostSignificant == FileSyncServiceHandler.flagsSynced)
        #expect(request.setFlags[0].leastSignificant == FileSyncServiceHandler.flagsSynced)
        #expect(request.clearFlags_p.isEmpty)
    }

    @Test
    func markSyncedWithFetchUnknownFilesSkipsUnknownAndNonPullableTypes() {
        let handler = FileSyncServiceHandler(fetchUnknownFiles: true)

        #expect(handler.markSynced(makeItem(uidMost: 1)) == nil)
        #expect(handler.markSynced(makeItem(uidMost: 2, gdxmlString: "TYPE_42")) == nil)
        // Sports (FIT_TYPE_3) is known but not pulled, so it is never
        // marked synced; settings (FIT_TYPE_2) is pulled — the sync
        // downloads and parses it, then marks it ready on the watch.
        #expect(handler.markSynced(makeItem(uidMost: 3, gdxmlString: "FIT_TYPE_3")) == nil)
        #expect(handler.markSynced(makeItem(uidMost: 5, gdxmlString: "FIT_TYPE_2")) != nil)
        #expect(handler.markSynced(makeItem(uidMost: 4, gdxmlString: "ErrorShutdownReports")) != nil)
    }

    @Test
    func garminFileTypeResolvesTypeNames() {
        #expect(GarminFileType.activity.typeName == "FIT_TYPE_4")
        #expect(GarminFileType.deviceXml.typeName == "DEVICE_XML")
        #expect(GarminFileType.errorShutdownReports.typeName == "ErrorShutdownReports")
        #expect(GarminFileType.ulfLogs.typeName == "ULFLogs")
        #expect(GarminFileType.settings.typeName == "FIT_TYPE_2")
        #expect(GarminFileType.downloadCourse.typeName == nil)
        #expect(GarminFileType.findByTypeName("fit_type_4") == .activity)
        #expect(GarminFileType.findByTypeName("DEVICE_XML") == .deviceXml)
        #expect(GarminFileType.findByTypeName("BLELogs") == nil)
    }
}

private func makeItem(
    uidMost: UInt64,
    uidLeast: UInt64 = 1,
    gdxmlString: String? = nil,
    gdxmlStringKey: UInt32? = nil,
    format: GDI_Proto_FileAccess_DataType.Format? = nil
) -> GDI_Proto_FileAccess_ItemReference {
    var item = GDI_Proto_FileAccess_ItemReference()
    var uid = GDI_Proto_DataTypes_UUID()
    uid.mostSignificant = uidMost
    uid.leastSignificant = uidLeast
    item.uid = uid

    if gdxmlString != nil || gdxmlStringKey != nil || format != nil {
        var dataType = GDI_Proto_FileAccess_DataType()
        if let gdxmlString {
            dataType.gdxmlString = gdxmlString
        }
        if let gdxmlStringKey {
            dataType.gdxmlStringKey = gdxmlStringKey
        }
        if let format {
            dataType.format = format
        }
        item.dataType = dataType
    }
    return item
}
