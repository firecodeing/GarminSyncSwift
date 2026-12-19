import Combine
import Foundation
import GarminCore
import GarminProtobuf

@MainActor
final class GarminFileSyncService: GarminFileSyncRepository {
    let syncStateSubject = CurrentValueSubject<GarminSyncState, Never>(.idle)
    let discoveredFilesSubject = CurrentValueSubject<[GarminSyncFile], Never>([])
    let downloadProgressSubject = CurrentValueSubject<DownloadProgress?, Never>(nil)

    private let bleRepository: BLEGarminRepository
    private var fileSyncHandler = FileSyncServiceHandler()
    private var incomingChunks: [UInt16: IncomingProtobufChunks] = [:]
    private var nextRequestId: UInt16 = 1
    private var pendingFileListRequest = false
    private var pendingPullItems: [GDI_Proto_FileAccess_ItemReference] = []
    private var transferHandlers: [UInt32: FileV2TransferHandler] = [:]
    private var transferHandleToItem: [UInt32: GDI_Proto_FileAccess_ItemReference] = [:]
    private var lastSeenPendingDownloadCount = 0
    private var lastSeenAwaitingHandleCount = 0

    #if canImport(SwiftData)
    @available(iOS 17, *)
    var syncPersistenceService: SyncPersistenceService?
    #endif

    var healthKitRepository: (any HealthKitRepository)?
    var hasRequestedHealthKitAuth = false

    init(bleRepository: BLEGarminRepository) {
        self.bleRepository = bleRepository
        bleRepository.onGFIDPacket = { [weak self] packet in
            Task { @MainActor in
                self?.handleGFIDPacket(packet)
            }
        }
    }

    var syncState: AnyPublisher<GarminSyncState, Never> {
        syncStateSubject.eraseToAnyPublisher()
    }

    var discoveredFiles: AnyPublisher<[GarminSyncFile], Never> {
        discoveredFilesSubject.eraseToAnyPublisher()
    }

    var downloadProgress: AnyPublisher<DownloadProgress?, Never> {
        downloadProgressSubject.eraseToAnyPublisher()
    }

    func reset() {
        fileSyncHandler = FileSyncServiceHandler()
        incomingChunks = [:]
        pendingFileListRequest = false
        pendingPullItems = []
        transferHandlers = [:]
        transferHandleToItem = [:]
        lastSeenPendingDownloadCount = 0
        lastSeenAwaitingHandleCount = 0
        downloadProgressSubject.send(nil)
        syncStateSubject.send(.idle)
        discoveredFilesSubject.send([])
    }

    // MARK: - File sync

    func requestFileList() {
        fileSyncHandler.resetPagination()
        incomingChunks = [:]
        pendingPullItems = []
        lastSeenPendingDownloadCount = 0
        lastSeenAwaitingHandleCount = 0
        pendingFileListRequest = true
        requestHealthKitAuthIfNeeded()
        sendPendingFileListRequest()
    }

    private func sendPendingFileListRequest() {
        guard
            pendingFileListRequest, let communicator = bleRepository.communicator,
            communicator.hasGFDIHandle else { return }
        discoveredFilesSubject.send([])
        syncStateSubject.send(.requestingFileList)
        sendSmart(fileSyncHandler.requestFileList())
    }

    // MARK: - GFDI packet handling

    struct IncomingProtobufChunks {
        var buffer: [UInt8]
        var receivedRanges: [(Int, Int)] = []
        var expectedTotal: Int

        init(expectedTotal total: Int) {
            buffer = Array(repeating: 0, count: total)
            expectedTotal = total
        }

        mutating func addChunk(offset: UInt32, data: [UInt8]) {
            let start = Int(offset)
            guard start >= 0, start + data.count <= expectedTotal else { return }
            for (i, byte) in data.enumerated() {
                buffer[start + i] = byte
            }
            receivedRanges.append((start, start + data.count))
        }

        var isComplete: Bool {
            guard !receivedRanges.isEmpty else { return false }
            let sorted = receivedRanges.sorted { $0.0 < $1.0 }
            var covered = 0
            for (start, end) in sorted {
                if start > covered { return false }
                covered = max(covered, end)
            }
            return covered >= expectedTotal
        }
    }

    func handleGFIDPacket(_ packet: [UInt8]) {
        guard let communicator = bleRepository.communicator else { return }
        guard let message = try? GFDIParser.parseIncoming(packet) else { return }
        if let ack = message.ackBytestream {
            communicator.sendMessage(ack)
        }
        guard let protobuf = message as? ProtobufMessage else { return }
        guard let smart = reassembleProtobuf(protobuf) else { return }
        guard smart.hasFileAccessService else { return }
        let service = smart.fileAccessService
        collectDiscoveredFiles(from: service)
        for reply in fileSyncHandler.handle(service) {
            var replySmart = GDI_Proto_Smart_Smart()
            replySmart.fileAccessService = reply
            sendSmart(replySmart)
        }
        processPendingDownloads()
        processAwaitingTransferHandles()
    }

    private func reassembleProtobuf(_ protobuf: ProtobufMessage) -> GDI_Proto_Smart_Smart? {
        if protobuf.isComplete {
            return parseSmart(protobuf.messageBytes)
        }
        var chunks = incomingChunks[protobuf.requestId]
            ?? IncomingProtobufChunks(expectedTotal: Int(protobuf.totalProtobufLength))
        chunks.addChunk(offset: protobuf.dataOffset, data: protobuf.messageBytes)
        guard chunks.isComplete else {
            incomingChunks[protobuf.requestId] = chunks
            return nil
        }
        incomingChunks.removeValue(forKey: protobuf.requestId)
        return parseSmart(chunks.buffer)
    }

    private func parseSmart(_ bytes: [UInt8]) -> GDI_Proto_Smart_Smart? {
        try? GDI_Proto_Smart_Smart(serializedData: Data(bytes))
    }

    private func sendSmart(_ smart: GDI_Proto_Smart_Smart) {
        guard let communicator = bleRepository.communicator else { return }
        do {
            let data = try smart.serializedData()
            let message = ProtobufMessage(
                garminMessage: .protobufRequest,
                requestId: nextRequestId,
                dataOffset: 0,
                totalProtobufLength: UInt32(data.count),
                messageBytes: [UInt8](data)
            )
            nextRequestId &+= 1
            communicator.sendMessage(message.packet)
        } catch {
            syncStateSubject.send(.failed("Could not encode request"))
        }
    }

    // MARK: - Downloads

    private func processPendingDownloads() {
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

    private func processAwaitingTransferHandles() {
        guard fileSyncHandler.awaitingTransferHandles.count > lastSeenAwaitingHandleCount else { return }
        let newHandles = fileSyncHandler.awaitingTransferHandles[lastSeenAwaitingHandleCount...]
        lastSeenAwaitingHandleCount = fileSyncHandler.awaitingTransferHandles.count
        for handle in newHandles {
            guard let communicator = bleRepository.communicator, transferHandlers[handle] == nil else { continue }
            guard !pendingPullItems.isEmpty else { continue }
            let item = pendingPullItems.removeFirst()
            transferHandleToItem[handle] = item
            let handler = FileV2TransferHandler(communicator: communicator, transferHandle: handle)
            let fileName = displayName(for: item)
            let totalBytes = item.dataSize == 0 ? nil : Int(item.dataSize)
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
                    await self?.processDownloadedFile(result: result, handle: handle)
                }
            }
            transferHandlers[handle] = handler
        }
    }

    private func processDownloadedFile(result: FileV2DownloadedData, handle: UInt32) async {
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
        guard let typeName, let fileType = GarminFileType.findByTypeName(typeName) else {
            markItemSynced(item)
            return
        }
        if fileType == .monitorA || fileType == .monitorDaily || fileType == .monitor {
            let parser = FitMonitoringParser()
            guard (try? parser.parse(result.data)) != nil else { return }
            #if canImport(SwiftData)
            if #available(iOS 17, *), let persistenceService = syncPersistenceService {
                let device = bleRepository.connectedDeviceSubject.value
                await persistenceService.persistAndExport(
                    monitoringSamples: parser.samples,
                    deviceId: device?.id.uuidString ?? "unknown",
                    deviceName: device?.name ?? "Garmin Watch"
                )
            }
            #endif
        } else if fileType == .sleep {
            let parser = FitSleepParser()
            guard (try? parser.parse(result.data)) != nil, let session = parser.session else { return }
            if let healthKit = healthKitRepository {
                do {
                    try await healthKit.exportSleepSession(session)
                } catch {
                    print("HealthKit sleep export failed: \(error)")
                }
            }
        }
        markItemSynced(item)
    }

    private func markItemSynced(_ item: GDI_Proto_FileAccess_ItemReference) {
        guard let service = fileSyncHandler.markSynced(item) else { return }
        var replySmart = GDI_Proto_Smart_Smart()
        replySmart.fileAccessService = service
        sendSmart(replySmart)
    }

    private func collectDiscoveredFiles(from service: GDI_Proto_FileAccess_Service) {
        var files = discoveredFilesSubject.value
        if service.hasItemListResponse {
            pendingFileListRequest = false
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

    private func displayName(for item: GDI_Proto_FileAccess_ItemReference) -> String {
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

    // MARK: - HealthKit auth

    private func requestHealthKitAuthIfNeeded() {
        guard !hasRequestedHealthKitAuth, let healthKitRepository else { return }
        hasRequestedHealthKitAuth = true
        let useCase = RequestHealthKitAuthorization(repository: healthKitRepository)
        Task {
            try? await useCase.execute()
        }
    }
}
