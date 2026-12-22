/*  Copyright (C) 2025-2026 José Rebelo, Thomas Kuehne
 Swift port for garmin_sync_ios.

 This file is part of Gadgetbridge, ported under the terms of the
 GNU Affero General Public License as published by the Free Software
 Foundation, either version 3 of the License, or (at your option) any
 later version.

 This program is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU Affero General Public License for more details.

 You should have received a copy of the GNU Affero General Public License
 along with this program.  If not, see <https://www.gnu.org/licenses/>. */

import GarminCore
import OSLog

public final class FileSyncServiceHandler {
    public static let flagsSynced: UInt64 = 42_405

    /// Called when the watch's sync-button notification arrives (M5). The
    /// owner starts the sync session like Android's
    /// `onFetchRecordedData(TYPE_ALL)`: per the legacy-flush toggle, with no
    /// battery status request. Replaces the former `syncButtonPressed` flag,
    /// which nothing consumed.
    public var onSyncButtonPressed: (() -> Void)?

    /// Called with the next item-list page request while the page that
    /// triggered it is still being elaborated, like Android's side-effect
    /// `sendProtobufRequest("continue file list", …)` inside
    /// `handleItemListResponse`: the continuation goes out before the page's
    /// ack, as a fresh request.
    public var onContinueFileList: ((GDI_Proto_FileAccess_Service) -> Void)?

    public let fetchUnknownFiles: Bool

    public private(set) var pendingDownloads: [GDI_Proto_FileAccess_ItemReference] = []
    public private(set) var downloadedEvents: [FileV2DownloadedEvent] = []
    public private(set) var awaitingTransferHandles: [UInt32] = []
    /// True while a synced-flags reset session lists every item on the
    /// watch, including items already marked synced, so their flags can be
    /// cleared. Item list responses are not turned into downloads while
    /// the reset is active.
    public private(set) var syncedFlagsResetActive = false

    private let logger = Logger(subsystem: "com.garminsync.GarminSyncIos", category: "filesync")

    private var nextPageId: UInt32?
    private var cursorId: UInt32?
    /// True while the item list is still being paginated: the last page
    /// carried a session id, so a follow-up page request is in flight or
    /// its response has not fully arrived. The final page carries no
    /// session id and clears this.
    public var isListingInProgress: Bool {
        cursorId != nil
    }

    /// Ends the current listing with the items collected so far: called
    /// when a page transfer stalls and never completes, so the owner can
    /// proceed with downloads instead of waiting forever.
    public func abortListing() {
        cursorId = nil
        nextPageId = nil
    }

    /// Items with an outstanding pull request, in request order. Each pull
    /// item response pops the oldest entry so a failed response can be
    /// attributed to the item it belongs to.
    private var pendingPullRequests: [GDI_Proto_FileAccess_ItemReference] = []

    public init(fetchUnknownFiles: Bool = false) {
        self.fetchUnknownFiles = fetchUnknownFiles
    }

    /// Clears pagination state so the next `requestFileList()` starts
    /// from the beginning instead of resuming a previous session. Outstanding
    /// pull requests are dropped as well: they belonged to the previous
    /// session and must not attribute a later response to a stale item.
    /// Recorded download events are cleared too, so a new sync session
    /// never replays a previous session's failures.
    public func resetPagination() {
        cursorId = nil
        nextPageId = nil
        pendingPullRequests = []
        downloadedEvents = []
        syncedFlagsResetActive = false
    }

    public func handle(_ fileSyncService: GDI_Proto_FileAccess_Service) -> [GDI_Proto_FileAccess_Service] {
        var replies: [GDI_Proto_FileAccess_Service] = []
        if fileSyncService.hasItemAddedNotification {
            handleItemAddedNotification(fileSyncService.itemAddedNotification)
        } else if fileSyncService.hasItemListResponse {
            if let reply = handleItemListResponse(fileSyncService.itemListResponse) {
                replies.append(reply)
            }
        } else if fileSyncService.hasPullItemResponse {
            handlePullItemResponse(fileSyncService.pullItemResponse)
        } else if fileSyncService.hasModifyFlagsResponse {
            // Log-only branch (M7): Android logs it, no action required.
            logger.debug("Got file modified flags: no action required")
        } else if fileSyncService.hasTransferStatusRequest {
            replies.append(transferStatusResponse())
        } else if fileSyncService.hasItemUpdatedNotification {
            // Log-only branch (M7): Android logs it, no action required.
            logger.debug("Got file updated flags: no action required")
        } else if fileSyncService.hasSyncButtonNotification {
            onSyncButtonPressed?()
        } else if fileSyncService.hasResourceUpdateNotification {
            // Log-only branch (M7): Android logs it, no action required.
            logger.debug("Got ResourceUpdateNotification: no action required")
        } else {
            logger.warning("Unhandled file sync service")
        }
        return replies
    }

    public func requestFileList() -> GDI_Proto_Smart_Smart {
        fileListRequest(excludingSynced: true)
    }

    /// Starts a session that lists every item on the watch, including items
    /// already marked synced, so their synced flag can be cleared with
    /// ``clearSyncedFlags(_:)``. While the reset is active, item list
    /// responses are not turned into downloads and pagination keeps
    /// requesting items without the synced-flag exclusion.
    public func beginSyncedFlagsReset() -> GDI_Proto_Smart_Smart {
        syncedFlagsResetActive = true
        return fileListRequest(excludingSynced: false)
    }

    private func fileListRequest(excludingSynced: Bool) -> GDI_Proto_Smart_Smart {
        var request = GDI_Proto_FileAccess_ItemListRequest()
        // Ask for everything in a single page. This watch firmware aborts
        // the second page of a paginated chunked list transfer every time,
        // while the first page always arrives complete; a large
        // max_item_count avoids pagination altogether (deviation from
        // Android, which leaves max_item_count unset).
        request.maxItemCount = 1000
        let flags = syncedFlagUuid()
        if excludingSynced {
            request.excludeAllFlags = [flags]
        }
        request.getFlags = [flags]
        if let cursorId {
            request.sessionID = cursorId
        } else if let nextPageId {
            request.transactionID = nextPageId
        }

        var service = GDI_Proto_FileAccess_Service()
        service.itemListRequest = request

        var smart = GDI_Proto_Smart_Smart()
        smart.fileAccessService = service
        return smart
    }

    public func requestFile(_ item: GDI_Proto_FileAccess_ItemReference) -> GDI_Proto_FileAccess_Service {
        pendingPullRequests.append(item)
        var pullRequest = GDI_Proto_FileAccess_PullItemDataRequest()
        pullRequest.item = item
        pullRequest.priority = 24
        pullRequest.supportedTransports = [.multilinkTransportPipe]
        pullRequest.offset = 0
        pullRequest.requestedCompressionWindow = 15

        var service = GDI_Proto_FileAccess_Service()
        service.pullItemRequest = pullRequest
        return service
    }

    public func markSynced(_ item: GDI_Proto_FileAccess_ItemReference) -> GDI_Proto_FileAccess_Service? {
        if fetchUnknownFiles {
            guard item.hasDataType, item.dataType.hasGdxmlString else {
                return nil
            }
            guard let fileType = GarminFileType.findByTypeName(item.dataType.gdxmlString), fileType.pull else {
                return nil
            }
        }

        var request = GDI_Proto_FileAccess_ModifyFlagsRequest()
        request.uid = item.uid
        request.setFlags = [syncedFlagUuid()]

        var service = GDI_Proto_FileAccess_Service()
        service.modifyFlagsRequest = request
        return service
    }

    /// Builds the request that clears the synced flag of one item, the
    /// inverse of ``markSynced(_:)``: the item becomes pullable again on
    /// the next file list request.
    public func clearSyncedFlags(
        _ item: GDI_Proto_FileAccess_ItemReference
    ) -> GDI_Proto_FileAccess_Service {
        var request = GDI_Proto_FileAccess_ModifyFlagsRequest()
        request.uid = item.uid
        request.clearFlags_p = [syncedFlagUuid()]

        var service = GDI_Proto_FileAccess_Service()
        service.modifyFlagsRequest = request
        return service
    }

    private func syncedFlagUuid() -> GDI_Proto_DataTypes_UUID {
        var uuid = GDI_Proto_DataTypes_UUID()
        uuid.mostSignificant = Self.flagsSynced
        uuid.leastSignificant = Self.flagsSynced
        return uuid
    }

    private func transferStatusResponse() -> GDI_Proto_FileAccess_Service {
        var response = GDI_Proto_FileAccess_TransferStatusResponse()
        response.nextTransferPriority = 1

        var service = GDI_Proto_FileAccess_Service()
        service.transferStatusResponse = response
        return service
    }

    private func handleItemAddedNotification(_ notification: GDI_Proto_FileAccess_ItemAddedNotification) {
        guard !syncedFlagsResetActive else { return }
        for file in notification.items {
            guard file.hasDataType else {
                continue
            }
            conditionallyDownload(file, rawTypeName: nil)
        }
    }

    private func handleItemListResponse(
        _ response: GDI_Proto_FileAccess_ItemListResponse
    ) -> GDI_Proto_FileAccess_Service? {
        if !response.hasStatus || response.status != .success {
            // M7: a non-SUCCESS status is logged while the items are still
            // processed, exactly like Android.
            logger.warning("Handling file list response with failed status; processing its items anyway")
        }
        if !syncedFlagsResetActive {
            var nameMap: [UInt32: String] = [:]
            for file in response.items {
                guard file.hasDataType else {
                    continue
                }
                let dataType = file.dataType
                if dataType.hasGdxmlStringKey, dataType.hasGdxmlString {
                    nameMap[dataType.gdxmlStringKey] = dataType.gdxmlString
                }

                let typeName = dataType.hasGdxmlString
                    ? dataType.gdxmlString
                    : nameMap[dataType.gdxmlStringKey]

                conditionallyDownload(file, rawTypeName: typeName)
            }
        }

        nextPageId = response.nextTransactionID

        cursorId = response.hasSessionID ? response.sessionID : nil
        if cursorId != nil {
            let request = syncedFlagsResetActive
                ? fileListRequest(excludingSynced: false)
                : requestFileList()
            // Android sends the continuation as a side-effect request while
            // elaborating the page (before its ack), not as a returned reply.
            onContinueFileList?(request.fileAccessService)
            return nil
        }
        syncedFlagsResetActive = false
        return nil
    }

    private func handlePullItemResponse(_ response: GDI_Proto_FileAccess_PullItemDataResponse) {
        let item = pendingPullRequests.isEmpty ? nil : pendingPullRequests.removeFirst()
        guard response.result == .success else {
            logger.warning("File download failed with status \(String(describing: response.result))")
            downloadedEvents.append(FileV2DownloadedEvent(item: item, success: false))
            return
        }
        awaitingTransferHandles.append(response.transferHandle)
    }

    private func conditionallyDownload(_ file: GDI_Proto_FileAccess_ItemReference, rawTypeName: String?) {
        let computedName: String?
        if let rawTypeName, !rawTypeName.isEmpty {
            computedName = rawTypeName
        } else if file.hasDataType, file.dataType.hasGdxmlString {
            computedName = file.dataType.gdxmlString
        } else if file.hasDataType, file.dataType.hasFormat {
            computedName = file.dataType.gdxmlStringKey == 3
                ? GarminFileType.deviceXml.typeName
                : "TYPE_\(file.dataType.gdxmlStringKey)"
        } else {
            return
        }
        guard let computedName else {
            return
        }

        let fileType = GarminFileType.findByTypeName(computedName)
        let typeName = fileType.map { $0.typeName ?? $0.name } ?? computedName

        if !fetchUnknownFiles {
            guard let fileType, fileType.pull else {
                return
            }
        }

        var actualFile = file
        if !file.hasDataType || !file.dataType.hasGdxmlString || file.dataType.gdxmlString != typeName {
            var dataType = GDI_Proto_FileAccess_DataType()
            dataType.gdxmlString = typeName
            actualFile.dataType = dataType
        }

        pendingDownloads.append(actualFile)
    }
}
