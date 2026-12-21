import Combine
import Foundation
import GarminCore
import GarminProtobuf
import OSLog

@MainActor
final class GarminFileSyncService: GarminFileSyncRepository {
    let syncStateSubject = CurrentValueSubject<GarminSyncState, Never>(.idle)
    let discoveredFilesSubject = CurrentValueSubject<[GarminSyncFile], Never>([])
    let downloadProgressSubject = CurrentValueSubject<DownloadProgress?, Never>(nil)
    let fileProcessingEventsSubject = PassthroughSubject<FileProcessingEvent, Never>()
    let batteryLevelSubject = CurrentValueSubject<Int?, Never>(nil)
    let lastSyncDateSubject = CurrentValueSubject<Date?, Never>(nil)

    private let bleRepository: BLEGarminRepository
    private let logger = Logger(subsystem: "com.garminsync.GarminSyncIos", category: "sync")
    private let messageHandlerChain = MessageHandlerChain()
    private let protobufMessageHandler = ProtobufMessageHandler()
    private var cancellables: Set<AnyCancellable> = []
    private var pendingFileListRequest = false
    /// Set when the first failure of the session halts the sync: no further
    /// file is requested, downloaded, processed, exported, or marked synced.
    private var syncHalted = false
    private var pullableFileCount = 0
    private var pendingPullItems: [GDI_Proto_FileAccess_ItemReference] = []
    /// The single pull request in flight, if any. Files are requested strictly
    /// one at a time: the watch rejects batches of simultaneous pull requests.
    private var activePullItem: GDI_Proto_FileAccess_ItemReference?
    private var transferHandlers: [UInt32: FileV2TransferHandler] = [:]
    var transferHandleToItem: [UInt32: GDI_Proto_FileAccess_ItemReference] = [:]
    private var lastSeenPendingDownloadCount = 0
    private var lastSeenAwaitingHandleCount = 0
    private var lastSeenDownloadedEventCount = 0

    /// The file sync handler owned by the protobuf message handler.
    private var fileSyncHandler: FileSyncServiceHandler {
        protobufMessageHandler.fileSyncHandler
    }

    #if canImport(SwiftData)
    @available(iOS 17, *)
    var syncPersistenceService: SyncPersistenceService?
    #endif

    var healthKitRepository: (any HealthKitRepository)?
    var hasRequestedHealthKitAuth = false

    init(bleRepository: BLEGarminRepository) {
        self.bleRepository = bleRepository
        protobufMessageHandler.onFileAccessService = { [weak self] service in
            self?.collectDiscoveredFiles(from: service)
        }
        messageHandlerChain.register(protobufMessageHandler)
        protobufMessageHandler.onBatteryLevel = { [weak self] level in
            self?.handleBatteryLevel(level)
        }
        bleRepository.connectedDevice.sink { [weak self] device in
            self?.loadPersistedStats(for: device)
        }.store(in: &cancellables)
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

    var fileProcessingEvents: AnyPublisher<FileProcessingEvent, Never> {
        fileProcessingEventsSubject.eraseToAnyPublisher()
    }

    var batteryLevel: AnyPublisher<Int?, Never> {
        batteryLevelSubject.eraseToAnyPublisher()
    }

    var lastSyncDate: AnyPublisher<Date?, Never> {
        lastSyncDateSubject.eraseToAnyPublisher()
    }

    func reset() {
        logger.log(level: .default, "reset: clearing sync session state")
        protobufMessageHandler.reset()
        pendingFileListRequest = false
        syncHalted = false
        pullableFileCount = 0
        pendingPullItems = []
        activePullItem = nil
        transferHandlers = [:]
        transferHandleToItem = [:]
        lastSeenPendingDownloadCount = 0
        lastSeenAwaitingHandleCount = 0
        lastSeenDownloadedEventCount = 0
        downloadProgressSubject.send(nil)
        syncStateSubject.send(.idle)
        discoveredFilesSubject.send([])
    }

    // MARK: - File sync

    func requestFileList() {
        logger.log(level: .default, "requestFileList: starting sync session")
        protobufMessageHandler.resetPagination()
        pendingPullItems = []
        activePullItem = nil
        syncHalted = false
        pullableFileCount = 0
        lastSeenPendingDownloadCount = 0
        lastSeenAwaitingHandleCount = 0
        lastSeenDownloadedEventCount = 0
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
        sendSmart(protobufMessageHandler.requestBatteryStatus())
    }

    // MARK: - GFDI packet handling

    func handleGFIDPacket(_ packet: [UInt8]) {
        guard let communicator = bleRepository.communicator else { return }
        guard let message = try? GFDIParser.parseIncoming(packet) else { return }
        if let statusMessage = message as? FileTransferDataStatusMessage {
            logger.log(
                level: .error,
                "gfdi: file transfer status \(String(describing: statusMessage.status)) transferStatus=\(String(describing: statusMessage.transferStatus)) dataOffset=\(statusMessage.dataOffset)"
            )
        } else if message is GenericStatusMessage {
            logger.log(level: .error, "gfdi: generic status message from watch")
        } else if let unhandled = message as? UnhandledMessage {
            logger.log(
                level: .error,
                "gfdi: unhandled message rawType=\(unhandled.rawMessageType) garminMessage=\(String(describing: unhandled.garminMessage))"
            )
        } else {
            logger.log(level: .default, "gfdi: received \(String(describing: type(of: message)))")
        }
        if let ack = message.ackBytestream {
            communicator.sendMessage(ack)
        }
        if let followup = messageHandlerChain.handle(message), let bytes = followup.outgoingMessage {
            communicator.sendMessage(bytes)
        }
        processDownloadedEvents()
        processPendingDownloads()
        processDownloadQueue()
        processAwaitingTransferHandles()
    }

    private func sendSmart(_ smart: GDI_Proto_Smart_Smart) {
        guard let communicator = bleRepository.communicator else { return }
        guard let message = protobufMessageHandler.wrap(smart) else {
            // The sync cannot continue without a wrapped message: halt it.
            logger.log(level: .error, "sendSmart: wrap failed; halting sync")
            halt()
            syncStateSubject.send(.failed(.encodingFailed))
            return
        }
        communicator.sendMessage(message.packet)
    }

    private func handleBatteryLevel(_ level: Int) {
        batteryLevelSubject.send(level)
        #if canImport(SwiftData)
        if
            #available(iOS 17, *), let persistenceService = syncPersistenceService,
            let device = bleRepository.connectedDeviceSubject.value
        {
            persistenceService.recordBatteryLevel(
                level,
                deviceId: device.id.uuidString,
                deviceName: device.name ?? "Garmin Watch"
            )
        }
        #endif
    }

    private func loadPersistedStats(for device: GarminDevice?) {
        guard let device else {
            batteryLevelSubject.send(nil)
            lastSyncDateSubject.send(nil)
            return
        }
        #if canImport(SwiftData)
        if #available(iOS 17, *), let persistenceService = syncPersistenceService {
            let stats = persistenceService.persistedStats(deviceId: device.id.uuidString)
            batteryLevelSubject.send(stats.batteryLevel)
            lastSyncDateSubject.send(stats.lastSyncDate)
            return
        }
        #endif
        batteryLevelSubject.send(nil)
        lastSyncDateSubject.send(nil)
    }

    private func recordSyncNow() {
        lastSyncDateSubject.send(Date())
        #if canImport(SwiftData)
        if
            #available(iOS 17, *), let persistenceService = syncPersistenceService,
            let device = bleRepository.connectedDeviceSubject.value
        {
            persistenceService.recordSync(
                deviceId: device.id.uuidString,
                deviceName: device.name ?? "Garmin Watch"
            )
        }
        #endif
    }

    // MARK: - Downloads

    /// Halts the current sync session: no further file is requested,
    /// downloaded, processed, exported, or marked synced. A new session
    /// (`requestFileList`) or `reset()` clears the halt.
    private func halt() {
        logger.log(level: .default, "halt: sync flow halted")
        syncHalted = true
        pendingPullItems = []
        activePullItem = nil
    }

    /// Terminates the session with the first failure. Later failures in the
    /// same session are dropped so the sync ends with a single failure alert.
    private func haltWithFailure(fileName: String, error: GarminSyncError) {
        guard !syncHalted else {
            logger.log(level: .default, "haltWithFailure: \(fileName) suppressed (already halted)")
            return
        }
        logger.log(level: .error, "haltWithFailure: \(fileName) \(error)")
        halt()
        fileProcessingEventsSubject.send(.failed(fileName: fileName, error: error))
    }

    /// Consumes failed pull-item responses recorded by the file sync handler:
    /// the failed item leaves `pendingPullItems` so its transfer can never be
    /// mispaired with another file, and the first failure halts the session
    /// with a terminal `.failed` event.
    private func processDownloadedEvents() {
        guard fileSyncHandler.downloadedEvents.count > lastSeenDownloadedEventCount else { return }
        let newEvents = fileSyncHandler.downloadedEvents[lastSeenDownloadedEventCount...]
        lastSeenDownloadedEventCount = fileSyncHandler.downloadedEvents.count
        for event in newEvents where !event.success {
            if syncHalted {
                // The session is already halted: drain the remaining failure
                // responses silently so the logs stay readable.
                continue
            }
            guard let item = event.item else {
                logger.log(level: .error, "processDownloadedEvents: failed response without item")
                continue
            }
            if activePullItem?.uid == item.uid {
                activePullItem = nil
            }
            pendingPullItems.removeAll { $0.uid == item.uid }
            let fileName = displayName(for: item)
            logger.log(
                level: .error,
                "failed pull-item uid \(item.uid.mostSignificant)-\(item.uid.leastSignificant) \(fileName)"
            )
            haltWithFailure(fileName: fileName, error: .fileProcessingFailed(fileName: fileName))
        }
    }

    private func processPendingDownloads() {
        guard !syncHalted else { return }
        guard fileSyncHandler.pendingDownloads.count > lastSeenPendingDownloadCount else { return }
        let newDownloads = fileSyncHandler.pendingDownloads[lastSeenPendingDownloadCount...]
        lastSeenPendingDownloadCount = fileSyncHandler.pendingDownloads.count
        pendingPullItems.append(contentsOf: newDownloads)
        logger.log(
            level: .default,
            "processPendingDownloads: queued \(newDownloads.count) item(s), queue \(self.pendingPullItems.count)"
        )
    }

    /// Requests files strictly one at a time, matching the reference
    /// Gadgetbridge flow: a new pull request goes out only when no pull
    /// request and no transfer are in flight. The watch rejects batches of
    /// simultaneous pull requests, so flooding the queue fails every download.
    private func processDownloadQueue() {
        guard !syncHalted else { return }
        guard activePullItem == nil, transferHandlers.isEmpty else { return }
        guard !pendingPullItems.isEmpty else { return }
        let item = pendingPullItems.removeFirst()
        activePullItem = item
        let uidDescription = "\(item.uid.mostSignificant)-\(item.uid.leastSignificant)"
        logger.log(
            level: .default,
            "processDownloadQueue: requesting uid \(uidDescription) \(self.displayName(for: item))"
        )
        var replySmart = GDI_Proto_Smart_Smart()
        replySmart.fileAccessService = fileSyncHandler.requestFile(item)
        sendSmart(replySmart)
    }

    private func processAwaitingTransferHandles() {
        guard !syncHalted else {
            logger.log(level: .default, "processAwaitingTransferHandles: suppressed (sync halted)")
            return
        }
        // The cursor only advances past transfers that were actually paired
        // (or already own a handler): a transfer that cannot be paired yet
        // because no pull item is outstanding stays in place and is retried
        // on the next GFDI packet.
        var index = lastSeenAwaitingHandleCount
        while index < fileSyncHandler.awaitingTransferHandles.count {
            let handle = fileSyncHandler.awaitingTransferHandles[index]
            guard let communicator = bleRepository.communicator, transferHandlers[handle] == nil else {
                index += 1
                continue
            }
            guard let item = activePullItem else {
                logger.log(level: .default, "awaiting handle \(handle) skipped (no active pull request)")
                break
            }
            activePullItem = nil
            transferHandleToItem[handle] = item
            let handler = FileV2TransferHandler(communicator: communicator, transferHandle: handle)
            let fileName = displayName(for: item)
            logger.log(
                level: .default,
                "handle \(handle) paired with uid \(item.uid.mostSignificant)-\(item.uid.leastSignificant)"
            )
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
            index += 1
        }
        lastSeenAwaitingHandleCount = index
    }

    func processDownloadedFile(result: FileV2DownloadedData, handle: UInt32) async {
        defer {
            transferHandlers.removeValue(forKey: handle)
            transferHandleToItem.removeValue(forKey: handle)
            // The transfer slot is free again: request the next file.
            processDownloadQueue()
        }
        // A halted session discards in-flight transfer results: their items
        // stay unsynced and no event is emitted.
        guard !syncHalted else {
            logger.log(level: .default, "processDownloadedFile: suppressed (sync halted), handle \(handle)")
            return
        }
        let item = transferHandleToItem[handle]
        let fileName = item.map { displayName(for: $0) } ?? "Unknown item"
        guard result.success, !result.data.isEmpty, let item, item.hasDataType else {
            // Every download outcome terminates the item: a failed or empty
            // transfer, or an unidentifiable item, fails instead of returning
            // silently so the sync UI never hangs on a dropped file. The
            // failure halts the session.
            logger.log(
                level: .error,
                "download failed: \(fileName) bytes=\(result.data.count) handle=\(handle) ok=\(result.success)"
            )
            haltWithFailure(fileName: fileName, error: .fileProcessingFailed(fileName: fileName))
            return
        }
        logger.log(level: .default, "download ok: \(fileName) bytes=\(result.data.count) handle=\(handle)")
        fileProcessingEventsSubject.send(.downloaded(fileName: fileName))
        let typeName: String?
        if item.dataType.hasGdxmlString {
            typeName = item.dataType.gdxmlString
        } else if item.dataType.hasFormat {
            typeName = item.dataType.gdxmlStringKey == 3 ? GarminFileType.deviceXml.typeName : nil
        } else {
            typeName = nil
        }
        guard let typeName, let fileType = GarminFileType.findByTypeName(typeName) else {
            logger.log(level: .default, "processDownloadedFile: no file type for \(fileName); marking synced")
            markItemSynced(item)
            fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: fileName))
            return
        }
        logger.log(level: .default, "processDownloadedFile: \(fileName) parsed as \(String(describing: fileType))")
        do {
            guard let parsed = try FitParserRegistry.parse(result.data, fileType: fileType) else {
                // No typed parser for this file type: mark the item synced and
                // discard the bytes.
                logger.log(level: .default, "processDownloadedFile: no parser for \(fileName); marking synced")
                markItemSynced(item)
                fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: fileName))
                return
            }
            if case .sleep(let sleepData) = parsed, fileType == .sleep, sleepData.session == nil {
                logger.log(level: .error, "processDownloadedFile: \(fileName) sleep data has no session")
                haltWithFailure(fileName: fileName, error: .fileProcessingFailed(fileName: fileName))
                return
            }
            #if canImport(SwiftData)
            if #available(iOS 17, *), let persistenceService = syncPersistenceService {
                let device = bleRepository.connectedDeviceSubject.value
                await persistenceService.persist(
                    parsed,
                    deviceId: device?.id.uuidString ?? "unknown",
                    deviceName: device?.name ?? "Garmin Watch"
                )
                logger.log(level: .default, "processDownloadedFile: \(fileName) persisted locally")
                fileProcessingEventsSubject.send(.persistedLocally(fileName: fileName))
            }
            #endif
            if await exportToHealthKit(parsed, fileName: fileName) {
                logger.log(level: .default, "processDownloadedFile: \(fileName) exported to HealthKit")
                fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: fileName))
                // Only a successful HealthKit export marks the item synced on
                // the watch; on failure it stays unsynced for the next sync.
                markItemSynced(item)
            } else {
                logger.log(level: .default, "processDownloadedFile: \(fileName) HealthKit export failed")
            }
        } catch {
            // A parse failure leaves the item un-synced so it is retried on
            // the next sync, and halts the current session.
            logger.log(level: .error, "processDownloadedFile: \(fileName) parse error \(error)")
            haltWithFailure(fileName: fileName, error: .fileProcessingFailed(fileName: fileName))
        }
    }

    /// Exports the data types that already have a HealthKit representation.
    /// New data types are persisted locally only.
    /// Returns true when the file finished processing so the caller can emit
    /// the completion event; export failures halt the session with .failed
    /// and return false.
    private func exportToHealthKit(_ parsed: FitParseResult, fileName: String) async -> Bool {
        guard let healthKit = healthKitRepository else { return true }
        do {
            switch parsed {
            case .monitoring(let data):
                for sample in data.samples {
                    guard let date = sample.date else { continue }
                    try await healthKit.exportActivitySample(
                        timestamp: date,
                        heartRate: sample.heartRate.map { Int($0) },
                        calories: sample.calories.map { Double($0) },
                        steps: sample.steps.map { Int($0) },
                        distance: sample.distance,
                        activeTime: sample.activeTime
                    )
                }
            case .sleep(let data):
                guard let session = data.session else { return true }
                try await healthKit.exportSleepSession(exportedSleepSession(from: session))
            case .hrv(let data):
                for sample in data.hrvSamples {
                    try await healthKit.exportHrvSample(exportedHrvSample(from: sample))
                }
            case .vitals(let data):
                // Blood pressure samples are not exported to HealthKit;
                // they stay persisted locally only.
                for sample in data.weights {
                    try await healthKit.exportWeightSample(exportedWeightSample(from: sample))
                }
            default:
                break
            }
            return true
        } catch {
            logger.log(level: .error, "exportToHealthKit: \(fileName) \(error)")
            haltWithFailure(fileName: fileName, error: .fileProcessingFailed(fileName: fileName))
            return false
        }
    }

    private func markItemSynced(_ item: GDI_Proto_FileAccess_ItemReference) {
        // No modify-flags write after the session has halted.
        guard !syncHalted else {
            logger.log(
                level: .default,
                "markItemSynced: uid \(item.uid.mostSignificant)-\(item.uid.leastSignificant) skipped (sync halted)"
            )
            return
        }
        logger.log(level: .default, "markItemSynced: uid \(item.uid.mostSignificant)-\(item.uid.leastSignificant)")
        guard let service = fileSyncHandler.markSynced(item) else { return }
        var replySmart = GDI_Proto_Smart_Smart()
        replySmart.fileAccessService = service
        sendSmart(replySmart)
    }

    private func collectDiscoveredFiles(from service: GDI_Proto_FileAccess_Service) {
        var files = discoveredFilesSubject.value
        if service.hasItemListResponse {
            pendingFileListRequest = false
            let items = service.itemListResponse.items
            let pullable = pullableItems(in: items, resolvingNamesFromResponse: true)
            pullableFileCount += pullable.count
            logger.log(level: .default, "item list response: \(items.count) items, pullable \(self.pullableFileCount)")
            for entry in pullable {
                files.append(GarminSyncFile(name: displayName(for: entry.item, resolvedTypeName: entry.typeName)))
            }
        } else if service.hasItemAddedNotification {
            let items = service.itemAddedNotification.items
            let pullable = pullableItems(in: items, resolvingNamesFromResponse: false)
            pullableFileCount += pullable.count
            logger.log(
                level: .default,
                "item added notification: \(items.count) items, pullable \(self.pullableFileCount)"
            )
            for entry in pullable {
                files.append(GarminSyncFile(name: displayName(for: entry.item, resolvedTypeName: entry.typeName)))
            }
        } else {
            return
        }
        discoveredFilesSubject.send(files)
        syncStateSubject.send(.fileListReceived(pullableFileCount))
        recordSyncNow()
    }

    /// Counts the items that `FileSyncServiceHandler.conditionallyDownload`
    /// would pull, so the reported file list total matches the files that are
    /// actually downloaded. Item list responses resolve names through the
    /// `gdxmlStringKey` map of the same response, like
    /// `FileSyncServiceHandler.handleItemListResponse`; item added
    /// notifications do not resolve names that way.
    /// Returns the items that `FileSyncServiceHandler.conditionallyDownload`
    /// would pull, each paired with its resolved type name. Name resolution
    /// mirrors `FileSyncServiceHandler.handleItemListResponse`: only the
    /// first entry for a type carries the `gdxmlString`, later entries
    /// resolve through the `gdxmlStringKey` map of the same response.
    private func pullableItems(
        in items: [GDI_Proto_FileAccess_ItemReference],
        resolvingNamesFromResponse: Bool
    ) -> [(item: GDI_Proto_FileAccess_ItemReference, typeName: String)] {
        var nameMap: [UInt32: String] = [:]
        var pullable: [(item: GDI_Proto_FileAccess_ItemReference, typeName: String)] = []
        for item in items {
            var rawTypeName: String?
            if resolvingNamesFromResponse, item.hasDataType {
                let dataType = item.dataType
                if dataType.hasGdxmlStringKey, dataType.hasGdxmlString {
                    nameMap[dataType.gdxmlStringKey] = dataType.gdxmlString
                }
                rawTypeName = dataType.hasGdxmlString
                    ? dataType.gdxmlString
                    : nameMap[dataType.gdxmlStringKey]
            }
            if let typeName = pullableTypeName(for: item, rawTypeName: rawTypeName) {
                pullable.append((item, typeName))
            }
        }
        return pullable
    }

    /// Returns the resolved type name when the item would be pulled,
    /// mirroring the pull decision of
    /// `FileSyncServiceHandler.conditionallyDownload`; nil otherwise.
    private func pullableTypeName(
        for item: GDI_Proto_FileAccess_ItemReference,
        rawTypeName: String?
    ) -> String? {
        let computedName: String?
        if let rawTypeName, !rawTypeName.isEmpty {
            computedName = rawTypeName
        } else if item.hasDataType, item.dataType.hasGdxmlString {
            computedName = item.dataType.gdxmlString
        } else if item.hasDataType, item.dataType.hasFormat {
            computedName = item.dataType.gdxmlStringKey == 3
                ? GarminFileType.deviceXml.typeName
                : "TYPE_\(item.dataType.gdxmlStringKey)"
        } else {
            return nil
        }
        guard let computedName, let fileType = GarminFileType.findByTypeName(computedName) else {
            return nil
        }
        guard fileSyncHandler.fetchUnknownFiles || fileType.pull else {
            return nil
        }
        return computedName
    }

    private func displayName(
        for item: GDI_Proto_FileAccess_ItemReference,
        resolvedTypeName: String? = nil
    ) -> String {
        if item.hasDataType {
            if item.dataType.hasGdxmlString {
                let typeName = item.dataType.gdxmlString
                if let fileType = GarminFileType.findByTypeName(typeName) {
                    return fileType.localizedDisplayName
                }
                return typeName
            }
            if let resolvedTypeName, !resolvedTypeName.isEmpty {
                if let fileType = GarminFileType.findByTypeName(resolvedTypeName) {
                    return fileType.localizedDisplayName
                }
                return resolvedTypeName
            }
            if item.dataType.hasFormat {
                let key = item.dataType.gdxmlStringKey
                if key <= 255, let fileType = GarminFileType.from(dataType: 128, subType: UInt8(key)) {
                    return fileType.localizedDisplayName
                }
                return "Type \(key)"
            }
        }
        return "Unknown item"
    }

    // MARK: - HealthKit auth

    private func requestHealthKitAuthIfNeeded() {
        guard !hasRequestedHealthKitAuth, let healthKitRepository else { return }
        hasRequestedHealthKitAuth = true
        let useCase = RequestHealthKitAuthorizationUseCase(repository: healthKitRepository)
        Task {
            try? await useCase.execute()
        }
    }

    // MARK: - HealthKit export mapping

    /// Converts a parsed FIT sleep session into the domain entity exported
    /// through `HealthKitRepository`, preserving every field losslessly.
    private func exportedSleepSession(from session: FitSleepSession) -> ExportedSleepSession {
        ExportedSleepSession(
            inBedStartDate: session.inBedStartDate,
            inBedEndDate: session.inBedEndDate,
            events: session.events.map { event in
                ExportedSleepEvent(
                    startDate: event.startDate,
                    endDate: event.endDate,
                    stage: exportedSleepStage(from: event.stage)
                )
            }
        )
    }

    private func exportedSleepStage(from stage: SleepStage) -> ExportedSleepStage {
        switch stage {
        case .awake:
            return .awake
        case .light:
            return .light
        case .deep:
            return .deep
        case .rem:
            return .rem
        }
    }

    private func exportedHrvSample(from sample: FitHrvSample) -> ExportedHrvSample {
        ExportedHrvSample(timestamp: sample.timestamp, value: sample.value)
    }

    private func exportedWeightSample(from sample: FitWeightSample) -> ExportedWeightSample {
        ExportedWeightSample(
            date: sample.date,
            weight: sample.weight,
            percentFat: sample.percentFat,
            bmi: sample.bmi,
            muscleMass: sample.muscleMass,
            boneMass: sample.boneMass
        )
    }
}
