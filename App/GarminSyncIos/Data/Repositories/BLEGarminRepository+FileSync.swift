import Foundation
import GarminCore
import GarminProtobuf

extension BLEGarminRepository {
    func requestFileList() {
        fileSyncHandler = FileSyncServiceHandler()
        lastSeenPendingDownloadCount = 0
        lastSeenAwaitingHandleCount = 0
        pendingPullItems = []
        pendingFileListRequest = true
        sendPendingFileListRequest()
    }

    func sendPendingFileListRequest() {
        guard pendingFileListRequest, communicatorReady else { return }
        pendingFileListRequest = false
        discoveredFilesSubject.send([])
        syncStateSubject.send(.requestingFileList)
        sendSmart(fileSyncHandler.requestFileList())
        scheduleFileListTimeout()
    }

    func scheduleFileListTimeout() {
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard let self else { return }
            if case .requestingFileList = syncStateSubject.value {
                print("File list request timed out, retrying")
                self.requestFileList()
            }
        }
    }

    func processPendingDownloads() {
        guard fileSyncHandler.pendingDownloads.count > lastSeenPendingDownloadCount else { return }
        let newDownloads = fileSyncHandler.pendingDownloads[lastSeenPendingDownloadCount...]
        lastSeenPendingDownloadCount = fileSyncHandler.pendingDownloads.count
        for item in newDownloads {
            pendingPullItems.append(item)
            var replySmart = GDI_Proto_Smart_Smart()
            replySmart.fileAccessService = fileSyncHandler.requestFile(item)
            sendSmart(replySmart)
        }
    }

    func processAwaitingTransferHandles() {
        guard fileSyncHandler.awaitingTransferHandles.count > lastSeenAwaitingHandleCount else { return }
        let newHandles = fileSyncHandler.awaitingTransferHandles[lastSeenAwaitingHandleCount...]
        lastSeenAwaitingHandleCount = fileSyncHandler.awaitingTransferHandles.count
        for handle in newHandles {
            guard communicator != nil, transferHandlers[handle] == nil else { continue }
            let item = pendingPullItems.isEmpty ? nil : pendingPullItems.removeFirst()
            if let item {
                transferHandleToItem[handle] = item
            }
            let handler = FileV2TransferHandler(communicator: communicator!, transferHandle: handle)
            let fileName = item.flatMap { displayName(for: $0) } ?? "File"
            let totalBytes = item?.dataSize == 0 ? nil : Int(item?.dataSize ?? 0)
            handler.onProgress = { [weak self] received in
                Task { @MainActor in
                    guard let totalBytes else { return }
                    self?.downloadProgressSubject.send(DownloadProgress(
                        fileName: fileName,
                        bytesReceived: received,
                        totalBytes: totalBytes
                    ))
                }
            }
            handler.onComplete = { [weak self] result in
                Task { @MainActor in
                    self?.downloadProgressSubject.send(nil)
                    self?.processDownloadedFile(result: result, handle: handle)
                }
            }
            transferHandlers[handle] = handler
        }
    }

    func processDownloadedFile(result: FileV2DownloadedData, handle: UInt32) {
        defer {
            transferHandlers.removeValue(forKey: handle)
            transferHandleToItem.removeValue(forKey: handle)
        }
        guard result.success, !result.data.isEmpty else { return }
        guard let item = transferHandleToItem[handle], item.hasDataType else { return }
        let typeName: String?
        if item.dataType.hasGdxmlString {
            typeName = item.dataType.gdxmlString
        } else if item.dataType.hasFormat {
            typeName = item.dataType.gdxmlStringKey == 3 ? GarminFileType.deviceXml.typeName : nil
        } else {
            typeName = nil
        }
        guard let typeName, let fileType = GarminFileType.findByTypeName(typeName) else { return }
        guard fileType == .monitorA || fileType == .monitorDaily || fileType == .monitor else { return }
        let parser = FitMonitoringParser()
        guard (try? parser.parse(result.data)) != nil else { return }
        print("Parsed \(parser.samples.count) monitoring samples from \(typeName)")
    }

    func collectDiscoveredFiles(from service: GDI_Proto_FileAccess_Service) {
        var files = discoveredFilesSubject.value
        if service.hasItemListResponse {
            for item in service.itemListResponse.items {
                files.append(GarminSyncFile(name: displayName(for: item)))
            }
        } else if service.hasItemAddedNotification {
            for item in service.itemAddedNotification.items {
                files.append(GarminSyncFile(name: displayName(for: item)))
            }
        } else {
            return
        }
        discoveredFilesSubject.send(files)
        syncStateSubject.send(.fileListReceived(files.count))
    }

    func displayName(for item: GDI_Proto_FileAccess_ItemReference) -> String {
        if item.hasDataType {
            if item.dataType.hasGdxmlString {
                return item.dataType.gdxmlString
            }
            if item.dataType.hasFormat {
                return "Type \(item.dataType.gdxmlStringKey)"
            }
        }
        return "Unknown item"
    }
}
