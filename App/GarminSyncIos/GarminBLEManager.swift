//
//  GarminBLEManager.swift
//  GarminSyncIos
//
//  Created by buildmachine on 19/12/25.
//

import BLEKit
import Combine
import CoreBluetooth
import Foundation
import GarminCore
import GarminProtobuf

@MainActor
final class GarminBLEManager: ObservableObject {
    enum ConnectionState: Equatable {
        case disconnected
        case connecting
        case connected
        case reconnecting
    }

    enum SyncState: Equatable {
        case idle
        case requestingFileList
        case fileListReceived(Int)
        case failed(String)
    }

    @Published var bluetoothState: CBManagerState = .unknown
    @Published var connectionState: ConnectionState = .disconnected
    @Published var isScanning = false
    @Published var discoveredDevices: [DiscoveredGarminDevice] = []
    @Published var connectedDevice: DiscoveredGarminDevice?
    @Published var errorMessage: String?
    @Published var syncState: SyncState = .idle
    @Published var discoveredFiles: [String] = []

    private var central: GarminBLECentral?
    private var communicator: CommunicatorV2?
    private var fileSyncHandler = FileSyncServiceHandler()
    private var incomingChunks: [UInt16: IncomingProtobufChunks] = [:]
    private var nextRequestId: UInt16 = 1

    private struct IncomingProtobufChunks {
        var data = Data()
        var expectedTotal: Int
    }

    func start() {
        guard central == nil else { return }
        central = GarminBLECentral(delegate: self, onGFDIPacket: { [weak self] packet in
            Task { @MainActor in
                self?.handleGFIDPacket(packet)
            }
        })
    }

    func startScanning() {
        guard bluetoothState == .poweredOn, connectedDevice == nil else { return }
        discoveredDevices = []
        central?.scan()
        isScanning = true
    }

    func stopScanning() {
        central?.stopScan()
        isScanning = false
    }

    func connect(to device: DiscoveredGarminDevice) {
        stopScanning()
        errorMessage = nil
        connectionState = .connecting
        central?.connect(device)
    }

    func disconnect() {
        if let device = connectedDevice {
            central?.disconnect(device)
        }
        connectedDevice = nil
        connectionState = .disconnected
        resetSync()
    }

    private var syncOnConnect: Bool {
        guard UserDefaults.standard.object(forKey: "syncOnConnect") != nil else { return true }
        return UserDefaults.standard.bool(forKey: "syncOnConnect")
    }

    private func attachCommunicator(_ communicator: CommunicatorV2) {
        self.communicator = communicator
        communicator.onGFDIReady = { [weak self] in
            Task { @MainActor in
                self?.requestFileListIfEnabled()
            }
        }
    }

    private func requestFileListIfEnabled() {
        guard syncOnConnect else { return }
        discoveredFiles = []
        incomingChunks = [:]
        syncState = .requestingFileList
        sendSmart(fileSyncHandler.requestFileList())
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
            syncState = .failed("Could not encode request")
        }
    }

    private func handleGFIDPacket(_ packet: [UInt8]) {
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
    }

    private func reassembleProtobuf(_ protobuf: ProtobufMessage) -> GDI_Proto_Smart_Smart? {
        if protobuf.isComplete {
            return parseSmart(protobuf.messageBytes)
        }
        var chunks = incomingChunks[protobuf.requestId]
            ?? IncomingProtobufChunks(expectedTotal: Int(protobuf.totalProtobufLength))
        chunks.data.append(contentsOf: protobuf.messageBytes)
        guard chunks.data.count >= chunks.expectedTotal else {
            incomingChunks[protobuf.requestId] = chunks
            return nil
        }
        incomingChunks.removeValue(forKey: protobuf.requestId)
        return parseSmart([UInt8](chunks.data))
    }

    private func parseSmart(_ bytes: [UInt8]) -> GDI_Proto_Smart_Smart? {
        try? GDI_Proto_Smart_Smart(serializedData: Data(bytes))
    }

    private func collectDiscoveredFiles(from service: GDI_Proto_FileAccess_Service) {
        if service.hasItemListResponse {
            for item in service.itemListResponse.items {
                discoveredFiles.append(displayName(for: item))
            }
        } else if service.hasItemAddedNotification {
            for item in service.itemAddedNotification.items {
                discoveredFiles.append(displayName(for: item))
            }
        } else {
            return
        }
        syncState = .fileListReceived(discoveredFiles.count)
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
        fileSyncHandler = FileSyncServiceHandler()
        incomingChunks = [:]
        syncState = .idle
        discoveredFiles = []
    }
}

extension GarminBLEManager: @MainActor GarminBLECentralDelegate {
    func garminCentral(_ central: GarminBLECentral, didUpdateState state: CBManagerState) {
        bluetoothState = state
        if state == .poweredOn {
            adoptConnectedDevice(from: central)
        } else {
            isScanning = false
            discoveredDevices = []
            connectedDevice = nil
            connectionState = .disconnected
            resetSync()
        }
    }

    private func adoptConnectedDevice(from central: GarminBLECentral) {
        guard connectedDevice == nil else { return }
        guard let device = central.connectedDevices().first else { return }
        central.stopScan()
        isScanning = false
        connectedDevice = device
        connectionState = .connecting
        central.connect(device)
    }

    func garminCentral(_ central: GarminBLECentral, didDiscover device: DiscoveredGarminDevice) {
        guard !discoveredDevices.contains(where: { $0.identifier == device.identifier }) else { return }
        discoveredDevices.append(device)
    }

    func garminCentral(_ central: GarminBLECentral, didConnect connection: GarminPeripheralConnection) {
        isScanning = false
        connectedDevice = DiscoveredGarminDevice(identifier: connection.identifier, name: connection.name)
        connectionState = .connected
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
            connectionState = .reconnecting
        } else {
            connectedDevice = nil
            connectionState = .disconnected
            resetSync()
        }
    }

    func garminCentral(
        _ central: GarminBLECentral,
        didFailToConnect device: DiscoveredGarminDevice,
        error: (any Error)?
    ) {
        connectionState = .disconnected
        errorMessage = error?.localizedDescription ?? "Failed to connect to \(device.name ?? "Unknown Device")"
    }
}
