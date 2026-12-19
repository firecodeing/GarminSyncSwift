import BLEKit
import Combine
import CoreBluetooth
import Foundation
import GarminCore
import GarminProtobuf

#if canImport(SwiftData)
import Persistence
#endif

@MainActor
final class BLEGarminRepository: GarminDeviceRepository, GarminFileSyncRepository {
    let bluetoothStateSubject = CurrentValueSubject<BluetoothState, Never>(.unknown)
    let connectionStateSubject = CurrentValueSubject<GarminConnectionState, Never>(.disconnected)
    let isScanningSubject = CurrentValueSubject<Bool, Never>(false)
    let discoveredDevicesSubject = CurrentValueSubject<[GarminDevice], Never>([])
    let connectedDeviceSubject = CurrentValueSubject<GarminDevice?, Never>(nil)
    let errorMessageSubject = CurrentValueSubject<String?, Never>(nil)
    let syncStateSubject = CurrentValueSubject<GarminSyncState, Never>(.idle)
    let discoveredFilesSubject = CurrentValueSubject<[GarminSyncFile], Never>([])
    let downloadProgressSubject = CurrentValueSubject<DownloadProgress?, Never>(nil)

    var central: GarminBLECentral?
    var communicator: CommunicatorV2?
    var communicatorReady = false
    var fileSyncHandler = FileSyncServiceHandler()
    var incomingChunks: [UInt16: IncomingProtobufChunks] = [:]
    var nextRequestId: UInt16 = 1
    var pendingFileListRequest = false
    var pendingPullItems: [GDI_Proto_FileAccess_ItemReference] = []
    var transferHandlers: [UInt32: FileV2TransferHandler] = [:]
    var transferHandleToItem: [UInt32: GDI_Proto_FileAccess_ItemReference] = [:]
    var lastSeenPendingDownloadCount = 0
    var lastSeenAwaitingHandleCount = 0

    #if canImport(SwiftData)
    @available(iOS 17, *)
    var syncPersistenceService: SyncPersistenceService?
    #endif

    var healthKitRepository: (any HealthKitRepository)?
    var hasRequestedHealthKitAuth = false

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

    func resetSync() {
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
