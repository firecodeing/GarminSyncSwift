import BLEKit
import Combine
import CoreBluetooth
import Foundation
import GarminCore
import GarminProtobuf

@MainActor
final class BLEGarminRepository: GarminDeviceRepository, GarminFileSyncRepository {
    private let bluetoothStateSubject = CurrentValueSubject<BluetoothState, Never>(.unknown)
    private let connectionStateSubject = CurrentValueSubject<GarminConnectionState, Never>(.disconnected)
    private let isScanningSubject = CurrentValueSubject<Bool, Never>(false)
    private let discoveredDevicesSubject = CurrentValueSubject<[GarminDevice], Never>([])
    private let connectedDeviceSubject = CurrentValueSubject<GarminDevice?, Never>(nil)
    private let errorMessageSubject = CurrentValueSubject<String?, Never>(nil)
    private let syncStateSubject = CurrentValueSubject<GarminSyncState, Never>(.idle)
    private let discoveredFilesSubject = CurrentValueSubject<[GarminSyncFile], Never>([])
    private let downloadProgressSubject = CurrentValueSubject<DownloadProgress?, Never>(nil)

    var central: GarminBLECentral?
    var communicator: CommunicatorV2?
    var communicatorReady = false
    private var fileSyncHandler = FileSyncServiceHandler()
    private var incomingChunks: [UInt16: IncomingProtobufChunks] = [:]
    private var nextRequestId: UInt16 = 1
    private var pendingFileListRequest = false
    private var pendingPullItems: [GDI_Proto_FileAccess_ItemReference] = []
    private var transferHandlers: [UInt32: FileV2TransferHandler] = [:]
    private var transferHandleToItem: [UInt32: GDI_Proto_FileAccess_ItemReference] = [:]
    private var lastSeenPendingDownloadCount = 0
    private var lastSeenAwaitingHandleCount = 0

    private struct IncomingProtobufChunks {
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

    init(createCentral: Bool = true) {
        if createCentral {
            central = GarminBLECentral(delegate: self, onGFDIPacket: { [weak self] packet in
                Task { @MainActor in
                    self?.handleGFIDPacket(packet)
                }
            })
        }
    }

    var bluetoothState: AnyPublisher<BluetoothState, Never> {
        bluetoothStateSubject.eraseToAnyPublisher()
    }

    var connectionState: AnyPublisher<GarminConnectionState, Never> {
        connectionStateSubject.eraseToAnyPublisher()
    }

    var isScanning: AnyPublisher<Bool, Never> {
        isScanningSubject.eraseToAnyPublisher()
    }

    var discoveredDevices: AnyPublisher<[GarminDevice], Never> {
        discoveredDevicesSubject.eraseToAnyPublisher()
    }

    var connectedDevice: AnyPublisher<GarminDevice?, Never> {
        connectedDeviceSubject.eraseToAnyPublisher()
    }

    var errorMessage: AnyPublisher<String?, Never> {
        errorMessageSubject.eraseToAnyPublisher()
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

    func startScanning() {
        guard bluetoothStateSubject.value == .poweredOn, connectedDeviceSubject.value == nil else { return }
        discoveredDevicesSubject.send([])
        central?.scan()
        isScanningSubject.send(true)
    }

    func stopScanning() {
        central?.stopScan()
        isScanningSubject.send(false)
    }

    func connect(to device: GarminDevice) {
        stopScanning()
        errorMessageSubject.send(nil)
        connectionStateSubject.send(.connecting)
        central?.connect(DiscoveredGarminDevice(identifier: device.id, name: device.name, rssi: device.rssi))
    }

    func disconnect() {
        guard let device = connectedDeviceSubject.value else {
            connectedDeviceSubject.send(nil)
            connectionStateSubject.send(.disconnected)
            resetSync()
            return
        }
        central?.disconnect(DiscoveredGarminDevice(identifier: device.id, name: device.name, rssi: device.rssi))
    }

    func requestFileList() {
        fileSyncHandler = FileSyncServiceHandler()
        lastSeenPendingDownloadCount = 0
        lastSeenAwaitingHandleCount = 0
        pendingPullItems = []
        pendingFileListRequest = true
        sendPendingFileListRequest()
    }

    private func attachCommunicator(_ communicator: CommunicatorV2) {
        self.communicator = communicator
        communicatorReady = false
        communicator.onGFDIReady = { [weak self] in
            Task { @MainActor in
                self?.communicatorReady = true
                self?.sendPendingFileListRequest()
            }
        }
    }

    private func sendPendingFileListRequest() {
        guard pendingFileListRequest, communicatorReady else { return }
        pendingFileListRequest = false
        discoveredFilesSubject.send([])
        syncStateSubject.send(.requestingFileList)
        sendSmart(fileSyncHandler.requestFileList())
        scheduleFileListTimeout()
    }

    private func scheduleFileListTimeout() {
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard let self else { return }
            if case .requestingFileList = syncStateSubject.value {
                print("File list request timed out, retrying")
                self.requestFileList()
            }
        }
    }

    private func sendSmart(_ smart: GDI_Proto_Smart_Smart) {
        guard let communicator else { return }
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

    func handleGFIDPacket(_ packet: [UInt8]) {
        guard communicator != nil else { return }
        guard let message = try? GFDIParser.parseIncoming(packet) else { return }
        if let ack = message.ackBytestream {
            communicator?.sendMessage(ack)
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

    private func processDownloadedFile(result: FileV2DownloadedData, handle: UInt32) {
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

    private func collectDiscoveredFiles(from service: GDI_Proto_FileAccess_Service) {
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

    private func resetSync() {
        communicator = nil
        communicatorReady = false
        pendingFileListRequest = false
        fileSyncHandler = FileSyncServiceHandler()
        incomingChunks = [:]
        pendingPullItems = []
        transferHandlers = [:]
        transferHandleToItem = [:]
        lastSeenPendingDownloadCount = 0
        lastSeenAwaitingHandleCount = 0
        downloadProgressSubject.send(nil)
        syncStateSubject.send(.idle)
        discoveredFilesSubject.send([])
    }
}

extension BLEGarminRepository: @MainActor GarminBLECentralDelegate {
    func garminCentral(_ central: GarminBLECentral, didUpdateState state: CBManagerState) {
        bluetoothStateSubject.send(Self.bluetoothState(from: state))
        if state == .poweredOn {
            adoptConnectedDevice(from: central)
        } else {
            isScanningSubject.send(false)
            discoveredDevicesSubject.send([])
            connectedDeviceSubject.send(nil)
            connectionStateSubject.send(.disconnected)
            resetSync()
        }
    }

    func garminCentral(_ central: GarminBLECentral, didDiscover device: DiscoveredGarminDevice) {
        var devices = discoveredDevicesSubject.value
        guard !devices.contains(where: { $0.id == device.identifier }) else { return }
        devices.append(GarminDevice(id: device.identifier, name: device.name, rssi: device.rssi))
        discoveredDevicesSubject.send(devices)
    }

    func garminCentral(_ central: GarminBLECentral, didConnect connection: GarminPeripheralConnection) {
        isScanningSubject.send(false)
        connectedDeviceSubject.send(GarminDevice(id: connection.identifier, name: connection.name))
        connectionStateSubject.send(.connected)
        errorMessageSubject.send(nil)
        if let communicator = connection.communicator {
            attachCommunicator(communicator)
        }
    }

    func garminCentral(
        _ central: GarminBLECentral,
        didDisconnect connection: GarminPeripheralConnection,
        willAttemptReconnect: Bool
    ) {
        if willAttemptReconnect {
            connectionStateSubject.send(.reconnecting)
        } else {
            connectedDeviceSubject.send(nil)
            connectionStateSubject.send(.disconnected)
            resetSync()
        }
    }

    func garminCentral(
        _ central: GarminBLECentral,
        didFailToConnect device: DiscoveredGarminDevice,
        error: (any Error)?
    ) {
        connectionStateSubject.send(.disconnected)
        errorMessageSubject.send(
            error?.localizedDescription ?? "Failed to connect to \(device.name ?? "Unknown Device")"
        )
    }
}

extension BLEGarminRepository {
    fileprivate static func bluetoothState(from state: CBManagerState) -> BluetoothState {
        switch state {
        case .unknown:
            return .unknown
        case .resetting:
            return .resetting
        case .unsupported:
            return .unsupported
        case .unauthorized:
            return .unauthorized
        case .poweredOff:
            return .poweredOff
        case .poweredOn:
            return .poweredOn
        @unknown default:
            return .unknown
        }
    }

    private func adoptConnectedDevice(from central: GarminBLECentral) {
        guard connectedDeviceSubject.value == nil else { return }
        guard let device = central.connectedDevices().first else { return }
        central.stopScan()
        isScanningSubject.send(false)
        connectedDeviceSubject.send(GarminDevice(id: device.identifier, name: device.name, rssi: device.rssi))
        connectionStateSubject.send(.connecting)
        central.connect(device)
    }
}
