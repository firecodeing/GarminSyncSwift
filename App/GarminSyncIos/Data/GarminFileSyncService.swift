import Combine
import Foundation
import GarminCore
import GarminProtobuf
import OSLog
import UIKit

@MainActor
final class GarminFileSyncService: GarminFileSyncRepository {
    let syncStateSubject = CurrentValueSubject<GarminSyncState, Never>(.idle)
    let discoveredFilesSubject = CurrentValueSubject<[GarminSyncFile], Never>([])
    let downloadProgressSubject = CurrentValueSubject<DownloadProgress?, Never>(nil)
    let fileProcessingEventsSubject = PassthroughSubject<FileProcessingEvent, Never>()
    let batteryLevelSubject = CurrentValueSubject<Int?, Never>(nil)
    let lastSyncDateSubject = CurrentValueSubject<Date?, Never>(nil)

    private let bleRepository: BLEGarminRepository
    private let logger = SyncLogger(category: "sync")
    /// Minimum byte distance between two download progress emissions.
    private static let progressEmitIntervalBytes = 64 * 1024
    private let messageHandlerChain = MessageHandlerChain()
    /// The V1 GFDI transfer machinery (directory entries and V1 transfer
    /// status/chunk handling). Registered first in the chain, like Android's
    /// message handler order.
    private let fileTransferHandler = FileTransferHandler()
    private let protobufMessageHandler = ProtobufMessageHandler()
    private var cancellables: Set<AnyCancellable> = []
    /// The sync start requested before the GFDI service is registered, parked
    /// until `onGFDIReady` fires (M3).
    private var pendingSyncStart: PendingSyncStart?
    /// Set once the file list phase has started (first item list response or
    /// item added notification), so the drain check cannot fire prematurely
    /// during session start.
    private var fileListPhaseStarted = false
    /// Set once the download queue has fully drained and the completion event
    /// has been sent for this session.
    private var downloadPhaseFinished = false
    /// Bumped on every sync session start: the import phase stops importing
    /// the previous session's files when a new session is requested.
    private var syncSessionGeneration = 0
    /// True once the user requested a stop of the current sync session: no
    /// new pull requests go out, newly listed items are not queued, and the
    /// session ends idle at the drain instead of completing. Cleared when a
    /// new session is requested or the service resets.
    private var stopRequested = false
    private var pullableFileCount = 0
    private var pendingPullItems: [GDI_Proto_FileAccess_ItemReference] = []
    /// The single pull request in flight, if any. Files are requested strictly
    /// one at a time: the watch rejects batches of simultaneous pull requests.
    private var activePullItem: GDI_Proto_FileAccess_ItemReference?
    /// Transfer service registered ahead of the pull request, waiting for the
    /// watch to allocate its transfer handle.
    private var pendingTransferHandler: FileV2TransferHandler?
    private var transferHandlers: [UInt32: FileV2TransferHandler] = [:]
    var transferHandleToItem: [UInt32: GDI_Proto_FileAccess_ItemReference] = [:]
    /// Files downloaded in phase 1, waiting for the download queue to drain
    /// before the import phase processes them: persist, mark synced, export
    /// to HealthKit. The raw bytes are mirrored to the pending directory on
    /// disk as a local copy of the downloaded data.
    private var downloadedFiles: [(item: GDI_Proto_FileAccess_ItemReference, data: [UInt8])] = []
    /// Set once the import phase has started for this session, so the drain
    /// check cannot start it twice.
    private var importPhaseStarted = false
    private var lastSeenPendingDownloadCount = 0
    private var lastSeenAwaitingHandleCount = 0
    private var lastSeenDownloadedEventCount = 0
    /// True while a synced-flags reset session is listing the watch items;
    /// the synced flag of every listed item is cleared until the final
    /// page deactivates the reset mode in the file sync handler.
    private var syncedFlagsResetInFlight = false
    private var syncedFlagsClearedCount = 0
    /// The communicator the GFDI-ready hook ran for, so it runs once per
    /// connection; a new communicator re-arms it.
    private weak var gfdiReadyInitCommunicator: CommunicatorV2?
    /// The communicator the device-information identity reply was sent
    /// for, so it goes out once per connection.
    private weak var deviceInfoReplyCommunicator: CommunicatorV2?

    /// Writes non-FIT downloads to the export directory (A5).
    var fileExportRepository: (any GarminFileExportRepository)?

    /// Emits the transient persist-failure alert (FLAG-9).
    var presentTransientAlertUseCase: PresentTransientAlertUseCaseProtocol?

    /// Real device identity for the device-information reply (M1). Defaults to
    /// the current device's UIDevice values; tests inject fixed identities.
    var deviceInformationIdentity: (bluetoothName: String, manufacturer: String, device: String)?

    /// Generic (anonymized) identity sent to the watch for privacy.
    private static let genericIdentity = (
        bluetoothName: "Garmin Sync",
        manufacturer: "Generic",
        device: "Device"
    )

    /// Whether to send a device-information reply. Reads the UserDefaults
    /// setting written by DebugSettingsScreenViewModel.
    private var deviceInfoReplyEnabled: Bool {
        UserDefaults.standard.object(forKey: "deviceInfoReplyEnabled") as? Bool ?? true
    }

    /// The file sync handler owned by the protobuf message handler.
    private var fileSyncHandler: FileSyncServiceHandler {
        protobufMessageHandler.fileSyncHandler
    }

    #if canImport(SwiftData)
    @available(iOS 17, *)
    var syncPersistenceService: (any GarminSyncPersistenceRepository)?
    #endif

    var healthKitRepository: (any HealthKitRepository)?
    var hasRequestedHealthKitAuth = false

    /// The trigger of a parked sync start (M3).
    private enum PendingSyncStart {
        /// Phone sync button (TYPE_SYNC): battery status request + start.
        case phoneButton
        /// Watch sync button (TYPE_ALL): start only, no battery request.
        case watchButton
    }

    init(bleRepository: BLEGarminRepository) {
        self.bleRepository = bleRepository
        messageHandlerChain.register(fileTransferHandler)
        messageHandlerChain.register(protobufMessageHandler)
        fileTransferHandler.onDirectoryReceived = { [weak self] in
            // A directory entry arrived: request the V2 file list
            // (sent during elaboration, like Android's side-effect send).
            self?.requestV2FileList()
        }
        protobufMessageHandler.onFileAccessService = { [weak self] service in
            self?.collectDiscoveredFiles(from: service)
        }
        protobufMessageHandler.onSyncButtonPressed = { [weak self] in
            self?.handleWatchSyncButton()
        }
        protobufMessageHandler.onContinueFileList = { [weak self] service in
            // The continuation is a side-effect request sent while the page
            // is being elaborated (before its ack), matching Android's
            // sendProtobufRequest("continue file list", …) inside the handler.
            self?.sendSmartFileAccess(service)
        }
        protobufMessageHandler.onBatteryLevel = { [weak self] level in
            self?.handleBatteryLevel(level)
        }
        bleRepository.onGFDIReady = { [weak self] in
            self?.handleGFDIReady()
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
        pendingSyncStart = nil
        fileListPhaseStarted = false
        downloadPhaseFinished = false
        pullableFileCount = 0
        pendingPullItems = []
        activePullItem = nil
        pendingTransferHandler = nil
        transferHandlers = [:]
        transferHandleToItem = [:]
        downloadedFiles = []
        importPhaseStarted = false
        syncSessionGeneration += 1
        sweepDownloadedFileCopies()
        lastSeenPendingDownloadCount = 0
        lastSeenAwaitingHandleCount = 0
        lastSeenDownloadedEventCount = 0
        syncedFlagsResetInFlight = false
        stopRequested = false
        gfdiReadyInitCommunicator = nil
        deviceInfoReplyCommunicator = nil
        downloadProgressSubject.send(nil)
        syncStateSubject.send(.idle)
        discoveredFilesSubject.send([])
    }

    // MARK: - File sync

    /// Phone sync button (TYPE_SYNC): battery status request + start.
    /// Parked until the GFDI service is registered (M3).
    func requestFileList() {
        logger.log(level: .default, "requestFileList: starting sync session")
        guard !syncedFlagsResetInFlight else {
            // A synced-flags reset lists the watch items with its own
            // pagination session; a concurrent sync list would share and
            // corrupt that state.
            logger.log(level: .error, "requestFileList: suppressed (synced-flags reset in progress)")
            return
        }
        protobufMessageHandler.resetPagination()
        pendingPullItems = []
        activePullItem = nil
        pendingTransferHandler = nil
        downloadPhaseFinished = false
        fileListPhaseStarted = false
        pullableFileCount = 0
        lastSeenPendingDownloadCount = 0
        lastSeenAwaitingHandleCount = 0
        lastSeenDownloadedEventCount = 0
        syncedFlagsResetInFlight = false
        stopRequested = false
        // A new session cancels a still-running import phase of the previous
        // one, and drops its un-imported downloads (they were not marked
        // synced, so the watch serves them again).
        syncSessionGeneration += 1
        downloadedFiles = []
        importPhaseStarted = false
        sweepDownloadedFileCopies()
        requestHealthKitAuthIfNeeded()
        pendingSyncStart = .phoneButton
        tryRunPendingSyncStart()
    }

    /// Graceful stop of the current sync session: the in-flight transfer runs
    /// to completion and its item is marked synced, no new pull request goes
    /// out, newly listed items are not queued, and the session ends idle at
    /// the drain. A no-op without an active session or during a
    /// synced-flags reset.
    func requestStopSync() {
        guard isSyncSessionInProgress else { return }
        logger.log(level: .default, "requestStopSync: stopping the current sync session")
        stopRequested = true
        pendingPullItems = []
    }

    /// True while a sync session is in progress: the start was requested and
    /// the session has not drained. A fresh service, a finished session, and
    /// a synced-flags reset are not sessions.
    private var isSyncSessionInProgress: Bool {
        guard !downloadPhaseFinished, !syncedFlagsResetInFlight else { return false }
        if pendingSyncStart != nil { return true }
        switch syncStateSubject.value {
        case .requestingFileList, .fileListReceived:
            return true
        case .idle, .failed:
            return false
        }
    }

    /// Marks every file on the watch as not synced: lists all items,
    /// including the ones already marked synced, and clears their synced
    /// flag so the next sync pulls them again. Debug/reset action; the
    /// progress is written to the log. Suppressed while a sync is running.
    func resetSyncedFlags() {
        guard !syncedFlagsResetInFlight else { return }
        guard !isSyncSessionInProgress else {
            logger.log(level: .error, "resetSyncedFlags: suppressed (sync in progress)")
            return
        }
        // The reset lists every item from the first page: a cursor left by a
        // previous session would resume it instead.
        protobufMessageHandler.resetPagination()
        guard
            pendingPullItems.isEmpty, activePullItem == nil, transferHandlers.isEmpty,
            fileSyncHandler.pendingDownloads.isEmpty else
        {
            logger.log(level: .error, "resetSyncedFlags: suppressed (sync in progress)")
            return
        }
        guard let communicator = bleRepository.communicator, communicator.hasGFDIHandle else {
            logger.log(level: .error, "resetSyncedFlags: suppressed (no GFDI connection)")
            return
        }
        syncedFlagsResetInFlight = true
        syncedFlagsClearedCount = 0
        // The reset is not a sync session: keep the download-phase drain
        // detection from emitting a completion event for it.
        downloadPhaseFinished = true
        logger.log(level: .default, "resetSyncedFlags: requesting all items including synced")
        sendSmart(fileSyncHandler.beginSyncedFlagsReset())
    }

    /// Runs the parked sync start once the GFDI service is registered (M3).
    private func tryRunPendingSyncStart() {
        guard let pending = pendingSyncStart else { return }
        guard !syncedFlagsResetInFlight else {
            logger.log(level: .error, "tryRunPendingSyncStart: suppressed (synced-flags reset in progress)")
            pendingSyncStart = nil
            return
        }
        guard let communicator = bleRepository.communicator, communicator.hasGFDIHandle else { return }
        pendingSyncStart = nil
        syncSessionGeneration += 1
        discoveredFilesSubject.send([])
        syncStateSubject.send(.requestingFileList)
        startSyncSession(batteryRequest: pending == .phoneButton)
    }

    /// Starts the sync session: `batteryRequest` is true only for the phone
    /// sync button (TYPE_SYNC); the watch-initiated triggers never request a
    /// battery status (M5). No session-active guard: a re-entrant start
    /// mid-session re-runs the sequence exactly like Android (FLAG-4).
    /// Gadgetbridge #6700: some firmwares freeze on the legacy GFDI sync
    /// request, so the sync always starts with the direct V2 file list; the
    /// legacy sequence is not implemented.
    private func startSyncSession(batteryRequest: Bool) {
        guard let communicator = bleRepository.communicator, communicator.hasGFDIHandle else { return }
        if batteryRequest {
            sendSmart(protobufMessageHandler.requestBatteryStatus())
        }
        requestV2FileList()
    }

    /// Sends the V2 file list request: the sync start, and the step after a
    /// directory entry notification.
    private func requestV2FileList() {
        sendSmart(fileSyncHandler.requestFileList())
    }

    /// The watch sync button maps to Android's `onFetchRecordedData(TYPE_ALL)`:
    /// start with NO battery status request (M5).
    private func handleWatchSyncButton() {
        stopRequested = false
        // A watch-button session starts from the first page: without the
        // reset, a cursor left by a previous session resumes it on the very
        // first request (Android never resumes because its handler is
        // recreated per connection).
        protobufMessageHandler.resetPagination()
        pendingSyncStart = .watchButton
        tryRunPendingSyncStart()
    }

    /// GFDI-ready hook, once per connection: runs the parked sync start (M3).
    /// Sends the Android `completeInitialization` message burst: sync-ready
    /// event and battery status request. Gadgetbridge parity (P4).
    private func handleGFDIReady() {
        guard let communicator = bleRepository.communicator else { return }
        guard gfdiReadyInitCommunicator !== communicator else { return }
        gfdiReadyInitCommunicator = communicator
        logger.log(level: .default, "handleGFDIReady: GFDI service ready")
        // Send sync-ready event
        sendGFDI(SystemEventMessage(eventType: .syncReady, value: nil))
        // Request battery status
        sendSmart(protobufMessageHandler.requestBatteryStatus())
        tryRunPendingSyncStart()
    }

    // MARK: - GFDI packet handling

    func handleGFIDPacket(_ packet: [UInt8]) {
        guard let communicator = bleRepository.communicator else { return }
        guard let message = try? GFDIParser.parseIncoming(packet) else { return }
        if let statusMessage = message as? FileTransferDataStatusMessage {
            let status = String(describing: statusMessage.status)
            let transfer = String(describing: statusMessage.transferStatus)
            logger.log(
                level: .error,
                "gfdi: file transfer status \(status) transferStatus=\(transfer) dataOffset=\(statusMessage.dataOffset)"
            )
        } else if let protobufStatus = message as? ProtobufStatusMessage {
            logger.log(
                level: .error,
                "gfdi: protobuf status original=\(String(describing: protobufStatus.originalMessage)) status=\(String(describing: protobufStatus.status)) requestId=\(protobufStatus.requestId) statusCode=\(String(describing: protobufStatus.statusCode)) chunk=\(String(describing: protobufStatus.chunkStatus)) offset=\(protobufStatus.dataOffset)"
            )
        } else if let generic = message as? GenericStatusMessage {
            logger.log(
                level: .error,
                "gfdi: generic status from watch original=\(String(describing: generic.originalMessage)) id=\(generic.originalMessageId) status=\(String(describing: generic.status))"
            )
        } else if let protobuf = message as? ProtobufMessage {
            logger.log(
                level: .default,
                "gfdi: protobuf requestId=\(protobuf.requestId) offset=\(protobuf.dataOffset) total=\(protobuf.totalProtobufLength) bytes=\(protobuf.messageBytes.count)"
            )
        } else if let unhandled = message as? UnhandledMessage {
            let garminMessage = String(describing: unhandled.garminMessage)
            logger.log(
                level: .error,
                "gfdi: unhandled message rawType=\(unhandled.rawMessageType) garminMessage=\(garminMessage)"
            )
        } else {
            logger.log(level: .default, "gfdi: received \(String(describing: type(of: message)))")
        }

        // The packet order mirrors Android's onMessage: elaborate → ack →
        // reply → follow-up → queue processing.

        // 1. Elaborate: the handlers compute follow-ups and record processing
        //    outcomes (the protobuf ack override) before the ack is sent.
        let followup = messageHandlerChain.handle(message)

        // 2. Ack — processing-derived for protobuf messages (AC-9).
        if let ack = ackFor(message) {
            logger.log(level: .default, "sendAck: \(Self.hex(ack))")
            communicator.sendMessage(ack)
        }

        // 3. Reply — the device-information reply carries the real identity
        //    (M1), and the advertised max packet size is forwarded to the
        //    handlers unconditionally (M6.1, FLAG-2). Android never answers
        //    an incoming device-information message (its parsed instances
        //    never generate outgoing packets); answering every periodic one
        //    makes the watch abort the file list transfer, so the identity
        //    reply goes out once per connection instead.
        if let deviceInfo = message as? DeviceInformationMessage {
            logger.log(
                level: .default,
                "device information: model \(deviceInfo.deviceModel) software \(deviceInfo.softwareVersionString)"
            )
            if deviceInfoReplyEnabled, deviceInfoReplyCommunicator !== communicator {
                deviceInfoReplyCommunicator = communicator
                // Use generic identity for privacy; real identity is only
                // used if explicitly injected by tests.
                let identity = deviceInformationIdentity ?? Self.genericIdentity
                if let reply = try? deviceInfo.makeReplyPacket(
                    bluetoothName: identity.bluetoothName,
                    manufacturer: identity.manufacturer,
                    device: identity.device
                ) {
                    communicator.sendMessage(reply)
                }
            }
            protobufMessageHandler.setMaxPacketSize(Int(deviceInfo.maxPacketSize))
            fileTransferHandler.maxPacketSize = Int(deviceInfo.maxPacketSize)
        }

        // 4. Follow-up, plus any additional follow-ups the transfer handler
        //    queued beyond the first one.
        if let followup, let bytes = followup.outgoingMessage {
            logger.log(level: .default, "sendFollowup: \(Self.hex(bytes))")
            communicator.sendMessage(bytes)
        }
        for extra in fileTransferHandler.drainPendingFollowUps() {
            if let bytes = extra.outgoingMessage {
                communicator.sendMessage(bytes)
            }
        }

        // 5. Queue processing — only at incoming GFDI packets (FLAG-7, AC-19).
        processDownloadedEvents()
        processPendingDownloads()
        processDownloadQueue()
        processAwaitingTransferHandles()
        let stalledPages = protobufMessageHandler.purgeStaleIncomingChunks()
        if !stalledPages.isEmpty {
            // The watch aborts a page transfer without notice; without this
            // the partial reassembly and the pending cursor would block the
            // session forever. End the listing with the items collected.
            logger.log(
                level: .error,
                "item list page stalled (request \(stalledPages)); ending the file list with the items collected so far"
            )
            fileSyncHandler.abortListing()
        }
        finishDownloadPhaseIfDrained()
        if syncedFlagsResetInFlight, !fileSyncHandler.syncedFlagsResetActive {
            syncedFlagsResetInFlight = false
            logger.log(
                level: .default,
                "resetSyncedFlags: complete, \(self.syncedFlagsClearedCount) item(s) marked as not synced"
            )
        }
    }

    /// The ack for an incoming message: the default ack, unless the protobuf
    /// handler recorded an override while elaborating it (an unprocessable
    /// Smart is acked DISCARDED / UNKNOWN_REQUEST_ID, AC-9).
    private func ackFor(_ message: GFDIMessage) -> [UInt8]? {
        // Android aborts the whole onMessage when a file-transfer chunk fails
        // elaboration (offset mismatch, CRC mismatch): no ack is sent at all.
        if fileTransferHandler.consumeAckSuppression() {
            logger.log(level: .error, "sendAck: suppressed (elaboration failed)")
            return nil
        }
        guard let protobuf = message as? ProtobufMessage else { return message.ackBytestream }
        if let recorded = protobufMessageHandler.ackOverride(for: protobuf) {
            return recorded.outgoingMessage
        }
        return protobuf.ackBytestream
    }

    /// Wraps a fileAccessService in a Smart message and sends it.
    private func sendSmartFileAccess(_ service: GDI_Proto_FileAccess_Service) {
        var smart = GDI_Proto_Smart_Smart()
        smart.fileAccessService = service
        sendSmart(smart)
    }

    private func sendSmart(_ smart: GDI_Proto_Smart_Smart) {
        guard let communicator = bleRepository.communicator else { return }
        guard let message = protobufMessageHandler.wrap(smart) else {
            // The sync cannot continue without a wrapped message.
            logger.log(level: .error, "sendSmart: wrap failed; failing sync")
            syncStateSubject.send(.failed(.encodingFailed))
            return
        }
        var requestInfo = ""
        if let protobuf = message as? ProtobufMessage {
            requestInfo = " requestId=\(protobuf.requestId) total=\(protobuf.totalProtobufLength)"
        }
        logger.log(
            level: .default,
            "sendSmart: \(Self.describeSmart(smart))\(requestInfo) packet=\(Self.hex(message.packet))"
        )
        communicator.sendMessage(message.packet)
    }

    private static func hex(_ bytes: [UInt8]) -> String {
        HexEncoding.encode(bytes)
    }

    /// Compact description of an outgoing smart message for the sync logs.
    private static func describeSmart(_ smart: GDI_Proto_Smart_Smart) -> String {
        if smart.hasFileAccessService {
            let service = smart.fileAccessService
            if service.hasItemListRequest { return "fileAccess.itemListRequest" }
            if service.hasItemListResponse { return "fileAccess.itemListResponse" }
            if service.hasItemAddedNotification { return "fileAccess.itemAddedNotification" }
            if service.hasPullItemRequest { return "fileAccess.pullItemRequest" }
            if service.hasModifyFlagsRequest { return "fileAccess.modifyFlagsRequest" }
            return "fileAccess.other"
        }
        if smart.hasDeviceStatusService {
            let service = smart.deviceStatusService
            if service.hasRemoteDeviceBatteryStatusRequest { return "deviceStatus.batteryStatusRequest" }
            if service.hasRemoteDeviceBatteryStatusResponse { return "deviceStatus.batteryStatusResponse" }
            return "deviceStatus.other"
        }
        return "other"
    }

    private func sendGFDI(_ message: GFDIMessage) {
        guard let communicator = bleRepository.communicator, let bytes = message.outgoingMessage else { return }
        communicator.sendMessage(bytes)
    }

    /// The real device identity sent in the device-information reply (M1):
    /// the Bluetooth name (falling back to the app name when blank), the
    /// manufacturer, and the model.
    private static func currentDeviceIdentity() -> (bluetoothName: String, manufacturer: String, device: String) {
        let name = UIDevice.current.name
        let appName = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "GarminSync"
        return (
            bluetoothName: name.isEmpty ? appName : name,
            manufacturer: "Apple",
            device: UIDevice.current.model
        )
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

    /// Sends the sync-complete system event and the pipeline completion event
    /// once the download queue has fully drained: no pending item, no active
    /// pull request, no transfer in flight, and every queued download
    /// consumed. The drain is only possible after the file list phase
    /// started, so it cannot fire during session start. Runs only at
    /// incoming GFDI packets (FLAG-7).
    private func finishDownloadPhaseIfDrained() {
        guard !downloadPhaseFinished else { return }
        guard fileListPhaseStarted else { return }
        guard pendingPullItems.isEmpty, activePullItem == nil, transferHandlers.isEmpty else { return }
        guard lastSeenPendingDownloadCount == fileSyncHandler.pendingDownloads.count else { return }
        // A pagination page still streaming means more files are coming: the
        // queue looks drained only because the page has not elaborated yet.
        guard !protobufMessageHandler.isReassembling, !fileSyncHandler.isListingInProgress else { return }
        downloadPhaseFinished = true
        logger.log(level: .default, "finishDownloadPhaseIfDrained: queue drained")
        if stopRequested {
            // A user-requested stop ends the session as idle, not as a
            // completion: the pipeline returns to .idle and the downloaded
            // files were not marked synced, so they are pulled again in the
            // next session. The watch is still told the sync is over.
            downloadedFiles = []
            sendGFDI(SystemEventMessage(eventType: .syncComplete, value: nil))
            syncStateSubject.send(.idle)
        } else {
            // Every file is downloaded: the local import phase (persist,
            // HealthKit) runs before the session completes.
            startImportPhase()
        }
    }

    /// Consumes failed pull-item responses recorded by the file sync handler:
    /// the failed item leaves the queues so its transfer can never be mispaired
    /// with another file. B1: skip on first failure — log only, no retry, no
    /// re-queue, no failure summary.
    private func processDownloadedEvents() {
        guard fileSyncHandler.downloadedEvents.count > lastSeenDownloadedEventCount else { return }
        let newEvents = fileSyncHandler.downloadedEvents[lastSeenDownloadedEventCount...]
        lastSeenDownloadedEventCount = fileSyncHandler.downloadedEvents.count
        for event in newEvents where !event.success {
            guard let item = event.item else {
                logger.log(level: .error, "processDownloadedEvents: failed response without item")
                continue
            }
            if activePullItem?.uid == item.uid {
                // The pull was rejected after the transfer service was
                // registered: close it so the next item starts from a clean
                // slot.
                pendingTransferHandler?.abort(reason: "pull item rejected")
                pendingTransferHandler = nil
                activePullItem = nil
            }
            pendingPullItems.removeAll { $0.uid == item.uid }
            let fileName = displayName(for: item)
            logger.log(
                level: .error,
                "failed pull-item uid \(item.uid.mostSignificant)-\(item.uid.leastSignificant) \(fileName); skipping"
            )
        }
    }

    private func processPendingDownloads() {
        guard fileSyncHandler.pendingDownloads.count > lastSeenPendingDownloadCount else { return }
        let newDownloads = fileSyncHandler.pendingDownloads[lastSeenPendingDownloadCount...]
        lastSeenPendingDownloadCount = fileSyncHandler.pendingDownloads.count
        // A stopped session consumes the listed items without queueing them:
        // the cursor still advances so the drain check can fire, and the
        // drain detection is not re-armed.
        guard !stopRequested else { return }
        pendingPullItems.append(contentsOf: newDownloads)
        // New downloads arrived: re-arm the drain detection so the completion
        // fires at the true end of the session rather than at an earlier
        // momentarily empty queue.
        downloadPhaseFinished = false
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
        guard !stopRequested else { return }
        // The import phase runs after the queue drained: no new pull request
        // may start once the session moved on to importing.
        guard !importPhaseStarted else { return }
        // The watch aborts an item list page when a pull request or its
        // response arrives during the page transfer, so pulls wait until
        // the whole file list has been paginated.
        guard !protobufMessageHandler.isReassembling, !fileSyncHandler.isListingInProgress else { return }
        guard activePullItem == nil, transferHandlers.isEmpty, pendingTransferHandler == nil else { return }
        guard !pendingPullItems.isEmpty else { return }
        let item = pendingPullItems.removeFirst()
        activePullItem = item
        let uidDescription = "\(item.uid.mostSignificant)-\(item.uid.leastSignificant)"
        logger.log(
            level: .default,
            "processDownloadQueue: requesting uid \(uidDescription) \(self.displayName(for: item))"
        )
        guard let communicator = bleRepository.communicator else {
            logger.log(level: .error, "processDownloadQueue: no communicator; item stays queued")
            activePullItem = nil
            pendingPullItems.insert(item, at: 0)
            return
        }
        // The transfer service is registered only once the watch answers the
        // pull: while no transfer slot is active the watch ignores a file
        // transfer registration.
        let handler = FileV2TransferHandler(communicator: communicator)
        let fileName = displayName(for: item)
        let totalBytes = item.dataSize == 0 ? nil : Int(item.dataSize)
        // Progress is emitted per chunk otherwise; a multi-megabyte activity
        // file then floods the main actor with thousands of UI updates, which
        // starves the BLE callbacks that pace our own MLR acks. Throttle to
        // the first chunk and then every 64 KiB, before hopping to the main
        // actor. `onProgress` is invoked serially per chunk, so the captured
        // state needs no further synchronization.
        var lastEmittedBytes: Int?
        handler.onProgress = { [weak self] received in
            guard let totalBytes else { return }
            if let lastEmittedBytes, received - lastEmittedBytes < Self.progressEmitIntervalBytes {
                return
            }
            lastEmittedBytes = received
            Task { @MainActor in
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
                await self?.processDownloadedFile(result: result, handle: result.transferHandle)
            }
        }
        pendingTransferHandler = handler
        sendSmartFileAccess(fileSyncHandler.requestFile(item))
    }

    private func processAwaitingTransferHandles() {
        // The cursor only advances past transfers that were actually paired
        // (or already own a handler): a transfer that cannot be paired yet
        // because no pull item is outstanding stays in place and is retried
        // on the next GFDI packet. Pairing also starts the V2 transfer,
        // which the watch rejects while an item list page is streaming, so
        // pairing waits for the listing to be fully paginated as well.
        guard !protobufMessageHandler.isReassembling, !fileSyncHandler.isListingInProgress else { return }
        var index = lastSeenAwaitingHandleCount
        while index < fileSyncHandler.awaitingTransferHandles.count {
            let handle = fileSyncHandler.awaitingTransferHandles[index]
            guard transferHandlers[handle] == nil else {
                index += 1
                continue
            }
            guard let handler = pendingTransferHandler else {
                logger.log(level: .default, "awaiting handle \(handle) skipped (no pending transfer service)")
                break
            }
            guard let item = activePullItem else {
                logger.log(level: .default, "awaiting handle \(handle) skipped (no active pull request)")
                break
            }
            pendingTransferHandler = nil
            activePullItem = nil
            transferHandleToItem[handle] = item
            transferHandlers[handle] = handler
            logger.log(
                level: .default,
                "handle \(handle) paired with uid \(item.uid.mostSignificant)-\(item.uid.leastSignificant)"
            )
            handler.start()
            handler.beginTransfer(handle: handle)
            index += 1
        }
        lastSeenAwaitingHandleCount = index
    }

    /// Phase 1 of the sync flow, in the transfer-completion callback: record
    /// the downloaded file only. The raw bytes are saved to the pending
    /// directory as the local copy of the download, and the item waits for the
    /// import phase — nothing is parsed, persisted, marked synced, or exported
    /// to HealthKit yet, so the download queue keeps flowing. The next pull
    /// request runs at the next incoming GFDI packet (FLAG-7); the drain check
    /// also runs here because the last transfer no longer triggers any
    /// follow-up GFDI packet (mark-synced moved to the import phase).
    func processDownloadedFile(result: FileV2DownloadedData, handle: UInt32) async {
        // Defers run in reverse order: the slot cleanup runs first, then the
        // drain check — it must see the transfer slot already free, or it
        // can never fire after the last file.
        defer { finishDownloadPhaseIfDrained() }
        defer {
            transferHandlers.removeValue(forKey: handle)
            transferHandleToItem.removeValue(forKey: handle)
            downloadProgressSubject.send(nil)
        }
        guard let item = transferHandleToItem[handle], item.hasDataType else {
            // Without an identifiable item there is nothing to record: log
            // the result and drop it.
            logger.log(level: .error, "processDownloadedFile: unidentifiable item for handle \(handle)")
            return
        }
        let fileName = displayName(for: item)
        guard result.success, !result.data.isEmpty else {
            // B1: a failed or empty transfer skips the item on first failure —
            // log only, no retry, no re-queue, no summary.
            logger.log(
                level: .error,
                "download failed: \(fileName) bytes=\(result.data.count) handle=\(handle) ok=\(result.success); skipping"
            )
            return
        }
        logger.log(level: .default, "download ok: \(fileName) bytes=\(result.data.count) handle=\(handle)")
        saveDownloadedFileCopy(item: item, data: result.data)
        downloadedFiles.append((item, result.data))
        fileProcessingEventsSubject.send(.downloaded(fileName: fileName))
        // The recorded download re-opens the download phase: an earlier
        // drain may have closed it while this transfer was still in flight
        // (for example a list page without pullable items). No import phase
        // can be running when a transfer completes — the drain requires no
        // in-flight transfer — so resetting the flags cannot overlap two
        // import phases.
        downloadPhaseFinished = false
        importPhaseStarted = false
    }

    /// Phase 2 of the sync flow: every file was downloaded, so import them in
    /// order — parse → persist (SwiftData) or export-directory write (non-FIT,
    /// A5) → mark synced (B2) → HealthKit export best-effort. Runs after the
    /// download queue drained. The watch may stream further file-list pages
    /// while the batch imports: instead of stranding those files, the import
    /// phase re-opens the download phase and the session continues. A new sync
    /// session request stops the remaining imports (the files were not marked
    /// synced and are pulled again then).
    private func startImportPhase() {
        guard !importPhaseStarted else { return }
        importPhaseStarted = true
        logger.log(level: .default, "startImportPhase: importing \(self.downloadedFiles.count) downloaded file(s)")
        let generation = syncSessionGeneration
        Task { @MainActor [weak self] in
            while let self, !self.downloadedFiles.isEmpty, self.syncSessionGeneration == generation {
                let file = self.downloadedFiles.removeFirst()
                await self.importDownloadedFile(item: file.item, data: file.data)
            }
            guard let self, self.syncSessionGeneration == generation else { return }
            // New work arrived while the batch was importing (late pages,
            // failed-list retries): back to the download phase.
            if self.sessionHasOutstandingDownloads() {
                logger.log(level: .default, "startImportPhase: new downloads queued; resuming the download phase")
                self.downloadPhaseFinished = false
                self.importPhaseStarted = false
                self.processDownloadQueue()
                return
            }
            // M4: the watch is told first, then the pipeline completion event.
            self.sendGFDI(SystemEventMessage(eventType: .syncComplete, value: nil))
            self.fileProcessingEventsSubject.send(.allFilesProcessed)
        }
    }

    /// True while the watch still owes files: queued items, a pull in flight,
    /// a transfer, a page that has not elaborated into the queue yet, or a
    /// pagination page still streaming.
    private func sessionHasOutstandingDownloads() -> Bool {
        guard pendingPullItems.isEmpty, activePullItem == nil, transferHandlers.isEmpty else { return true }
        guard lastSeenPendingDownloadCount == fileSyncHandler.pendingDownloads.count else { return true }
        if protobufMessageHandler.isReassembling || fileSyncHandler.isListingInProgress { return true }
        return false
    }

    /// Imports one downloaded file: the per-file processing that used to run
    /// inline in the transfer-completion callback.
    private func importDownloadedFile(item: GDI_Proto_FileAccess_ItemReference, data: [UInt8]) async {
        let fileName = displayName(for: item)

        // Resolve the file type like Android's downloadFileFromServiceV2.onClose.
        let typeName: String?
        if item.dataType.hasGdxmlString {
            typeName = item.dataType.gdxmlString
        } else if item.dataType.hasFormat, item.dataType.gdxmlStringKey == 3 {
            typeName = GarminFileType.deviceXml.typeName
        } else {
            typeName = nil
        }
        let fileType = typeName.flatMap { GarminFileType.findByTypeName($0) }
        let sniffedExtension = ExportFileNaming.guessFileExtension(data)
        let assumeFit = fileType?.isFitFile ?? (sniffedExtension == "fit")

        if !assumeFit {
            // A5: a non-FIT download is written to the export directory, then
            // marked synced (B2).
            guard let fileExportRepository else {
                logger.log(
                    level: .error,
                    "importDownloadedFile: \(fileName) has no export repository wired; item stays unsynced"
                )
                return
            }
            do {
                try exportNonFitDownload(
                    repository: fileExportRepository,
                    item: item,
                    data: data,
                    typeName: typeName,
                    sniffedExtension: sniffedExtension
                )
            } catch {
                // Export-write failure: log only, no mark-synced, continue (B1/B2).
                logger.log(level: .error, "importDownloadedFile: \(fileName) export write failed \(error)")
                return
            }
            markItemSynced(item)
            fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: fileName))
            return
        }

        guard let fileType else {
            // FIT content without a resolvable file type: no typed parser can
            // handle it; mark synced and discard the bytes, like Android's
            // importer finding no records.
            logger.log(level: .default, "importDownloadedFile: \(fileName) has no resolvable type; marking synced")
            markItemSynced(item)
            fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: fileName))
            return
        }
        logger.log(level: .default, "importDownloadedFile: \(fileName) parsed as \(String(describing: fileType))")
        do {
            guard let parsed = try FitParserRegistry.parse(data, fileType: fileType) else {
                // No typed parser for this file type: mark the item synced and
                // discard the bytes.
                logger.log(level: .default, "importDownloadedFile: no parser for \(fileName); marking synced")
                markItemSynced(item)
                fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: fileName))
                return
            }
            #if canImport(SwiftData)
            if #available(iOS 17, *), let persistenceService = syncPersistenceService {
                let device = bleRepository.connectedDeviceSubject.value
                do {
                    try await persistenceService.persist(
                        parsed,
                        deviceId: device?.id.uuidString ?? "unknown",
                        deviceName: device?.name ?? "Garmin Watch"
                    )
                    logger.log(level: .default, "importDownloadedFile: \(fileName) persisted locally")
                    fileProcessingEventsSubject.send(.persistedLocally(fileName: fileName))
                } catch {
                    // FLAG-9 (documented deviation): the persist section
                    // failed — emit the transient alert and do NOT mark the
                    // item synced, so it is pulled again on the next sync.
                    logger.log(level: .error, "importDownloadedFile: \(fileName) persist failed \(error)")
                    presentPersistFailureAlert(fileName: fileName)
                    return
                }
            }
            #endif
            // B2: mark synced right after the successful download+import,
            // regardless of the HealthKit outcome.
            markItemSynced(item)
            if await exportToHealthKit(parsed, fileName: fileName) {
                logger.log(level: .default, "importDownloadedFile: \(fileName) exported to HealthKit")
            } else {
                // HealthKit export is best-effort (an iOS-only addition): log
                // only, the item is already marked synced.
                logger.log(level: .default, "importDownloadedFile: \(fileName) HealthKit export failed; log only")
            }
            fileProcessingEventsSubject.send(.exportedToHealthKit(fileName: fileName))
        } catch {
            // Parse exception: log only, no mark-synced, item stays unsynced (B1/B2).
            logger.log(level: .error, "importDownloadedFile: \(fileName) parse error \(error)")
        }
    }

    /// Writes a non-FIT download to the export directory (A5), mirroring
    /// Android's onClose: the file date comes from the modified time (non-zero)
    /// or the uid upper 32 bits, the suffix is the item UUID string, and the
    /// extension is content-sniffed with a "bin" fallback.
    private func exportNonFitDownload(
        repository: any GarminFileExportRepository,
        item: GDI_Proto_FileAccess_ItemReference,
        data: [UInt8],
        typeName: String?,
        sniffedExtension: String?
    ) throws {
        var fileDate: Date?
        if item.hasModifiedTime, item.modifiedTime != 0 {
            fileDate = GarminTimeUtils.garminTimestampToDate(item.modifiedTime)
        }
        if fileDate == nil, item.hasUid {
            let idTimestamp = UInt32(truncatingIfNeeded: item.uid.mostSignificant >> 32)
            if idTimestamp != 0, idTimestamp != 0xFFFF_FFFF {
                fileDate = GarminTimeUtils.garminTimestampToDate(idTimestamp)
            }
        }
        let suffix = item.hasUid ? Self.uuidString(item.uid) : ""
        let resolvedTypeName = typeName ?? (sniffedExtension ?? "bin").uppercased()
        let descriptor = ExportDescriptor(
            typeName: resolvedTypeName,
            date: fileDate,
            suffix: suffix,
            fileExtension: sniffedExtension ?? "bin"
        )
        try repository.exportDownload(data: data, descriptor: descriptor)
    }

    /// The item UUID string, formatted like `java.util.UUID.toString()`:
    /// lowercase hex in 8-4-4-4-12 groups.
    private static func uuidString(_ uid: GDI_Proto_DataTypes_UUID) -> String {
        let hex = hex16(uid.mostSignificant) + hex16(uid.leastSignificant)
        return [
            hex.prefix(8), hex.dropFirst(8).prefix(4), hex.dropFirst(12).prefix(4),
            hex.dropFirst(16).prefix(4), hex.suffix(12),
        ].joined(separator: "-")
    }

    private static func hex16(_ value: UInt64) -> String {
        let digits = String(value, radix: 16)
        return String(repeating: "0", count: 16 - digits.count) + digits
    }

    /// FLAG-9: the persist section failed — emit the transient, non-latching
    /// alert (the Android GB.toast equivalent) without latching the pipeline
    /// failure state.
    private func presentPersistFailureAlert(fileName: String) {
        presentTransientAlertUseCase?.execute(
            title: String(localized: "Sync Error"),
            message: String(format: NSLocalizedString("Could not save %@", comment: ""), fileName)
        )
    }

    /// Exports the data types that already have a HealthKit representation.
    /// New data types are persisted locally only. Returns true when the export
    /// finished; failures are logged by the caller and are best-effort only.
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
            return false
        }
    }

    private func markItemSynced(_ item: GDI_Proto_FileAccess_ItemReference) {
        logger.log(level: .default, "markItemSynced: uid \(item.uid.mostSignificant)-\(item.uid.leastSignificant)")
        // The item is fully processed: its local download copy is no longer
        // needed (the watch is told to stop serving the file next).
        removeDownloadedFileCopy(item)
        guard let service = fileSyncHandler.markSynced(item) else { return }
        sendSmartFileAccess(service)
    }

    // MARK: - Local download copies

    /// Directory holding the raw local copies of the files downloaded in the
    /// current sync session, until each file is imported.
    private var downloadedFileCopiesDirectory: URL {
        FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DownloadedSyncFiles", isDirectory: true)
    }

    private func downloadedFileCopyURL(_ item: GDI_Proto_FileAccess_ItemReference) -> URL {
        downloadedFileCopiesDirectory
            .appendingPathComponent("\(item.uid.mostSignificant)-\(item.uid.leastSignificant).garmin")
    }

    /// Saves the raw downloaded bytes to the pending directory (best effort:
    /// a failure is logged and the download continues, the import phase reads
    /// from memory).
    private func saveDownloadedFileCopy(item: GDI_Proto_FileAccess_ItemReference, data: [UInt8]) {
        let url = downloadedFileCopyURL(item)
        do {
            try FileManager.default.createDirectory(
                at: downloadedFileCopiesDirectory,
                withIntermediateDirectories: true
            )
            try Data(data).write(to: url, options: .atomic)
        } catch {
            logger.log(
                level: .error,
                "saveDownloadedFileCopy: uid \(item.uid.mostSignificant)-\(item.uid.leastSignificant) failed \(error)"
            )
        }
    }

    private func removeDownloadedFileCopy(_ item: GDI_Proto_FileAccess_ItemReference) {
        try? FileManager.default.removeItem(at: downloadedFileCopyURL(item))
    }

    /// Removes leftover copies of previous sessions: un-imported files are
    /// pulled again, and their copies are rewritten then.
    private func sweepDownloadedFileCopies() {
        do {
            try FileManager.default.removeItem(at: downloadedFileCopiesDirectory)
        } catch {
            let nsError = error as NSError
            guard nsError.code == NSFileNoSuchFileError else {
                logger.log(level: .error, "sweepDownloadedFileCopies: \(error)")
                return
            }
        }
    }

    private func sendClearSyncedFlags(_ item: GDI_Proto_FileAccess_ItemReference) {
        logger.log(
            level: .default,
            "sendClearSyncedFlags: uid \(item.uid.mostSignificant)-\(item.uid.leastSignificant)"
        )
        sendSmartFileAccess(fileSyncHandler.clearSyncedFlags(item))
    }

    private func collectDiscoveredFiles(from service: GDI_Proto_FileAccess_Service) {
        logger.log(level: .default, "fileAccess service: \(Self.describeService(service))")
        if service.hasItemListResponse || service.hasItemAddedNotification {
            // The file list phase has started: the drain check may now fire.
            fileListPhaseStarted = true
        }
        if syncedFlagsResetInFlight {
            // A synced-flags reset session is running: clear the synced
            // flag of every listed item instead of collecting files for
            // the sync list. This callback runs before the file sync
            // handler elaborates the response, so the final page is still
            // covered even though it deactivates the reset mode.
            if service.hasItemListResponse {
                for item in service.itemListResponse.items {
                    sendClearSyncedFlags(item)
                    syncedFlagsClearedCount += 1
                }
                logger.log(
                    level: .default,
                    "resetSyncedFlags: page cleared, \(self.syncedFlagsClearedCount) item(s) total"
                )
            }
            return
        }
        if stopRequested {
            // A stopped session no longer reports the file list: the pipeline
            // stays idle and late pagination pages cannot push it out of
            // .idle. The synced-flags reset branch above stays authoritative
            // because a reset and a stop are never active together.
            return
        }
        var files = discoveredFilesSubject.value
        if service.hasItemListResponse {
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

    /// Compact description of an incoming file-access service for the sync
    /// logs, so every watch message type is identifiable on device.
    private static func describeService(_ service: GDI_Proto_FileAccess_Service) -> String {
        if service.hasItemListResponse {
            return "itemListResponse(\(service.itemListResponse.items.count) items)"
        }
        if service.hasItemAddedNotification {
            return "itemAddedNotification(\(service.itemAddedNotification.items.count) items)"
        }
        if service.hasPullItemResponse {
            let response = service.pullItemResponse
            var parts = ["result=\(String(describing: response.result))", "handle=\(response.transferHandle)"]
            if response.hasTransport { parts.append("transport=\(String(describing: response.transport))") }
            if response.hasCompressionWindow { parts.append("compressionWindow=\(response.compressionWindow)") }
            if response.hasErrorCode { parts.append("errorCode=\(response.errorCode)") }
            if response.hasErrorSource { parts.append("errorSource=\(response.errorSource)") }
            return "pullItemResponse(\(parts.joined(separator: " ")))"
        }
        if service.hasModifyFlagsResponse { return "modifyFlagsResponse" }
        if service.hasTransferStatusRequest {
            let request = service.transferStatusRequest
            var parts: [String] = []
            if request.hasUid { parts.append("uid=\(request.uid)") }
            if request.hasTransferHandle { parts.append("handle=\(request.transferHandle)") }
            if request.hasFailureReason { parts.append("failure=\(String(describing: request.failureReason))") }
            if request.hasTransportStatus { parts.append("transportStatus=\(request.transportStatus)") }
            if request.hasTransportErrorCode { parts.append("transportError=\(request.transportErrorCode)") }
            if request.hasNewPriority { parts.append("newPriority=\(request.newPriority)") }
            return "transferStatusRequest(\(parts.joined(separator: " ")))"
        }
        if service.hasItemUpdatedNotification { return "itemUpdatedNotification" }
        if service.hasSyncButtonNotification { return "syncButtonNotification" }
        if service.hasResourceUpdateNotification { return "resourceUpdateNotification" }
        return "unknown"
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
