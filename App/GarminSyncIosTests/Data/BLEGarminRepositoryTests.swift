import BLEKit
import Foundation
import GarminCore
import GarminProtobuf
import Testing
@testable import GarminSyncIos

@MainActor
struct BLEGarminRepositoryTests {
    // MARK: - Bluetooth state

    @Test
    func didUpdateStatePoweredOffUpdatesBluetoothState() {
        let repository = BLEGarminRepository(createCentral: false)
        var states: [BluetoothState] = []
        let cancellable = repository.bluetoothState.sink { states.append($0) }

        repository.garminCentral(makeCentral(), didUpdateState: .poweredOff)

        #expect(states.last == .poweredOff)
        withExtendedLifetime(cancellable) {}
    }

    @Test
    func didUpdateStatePoweredOnUpdatesBluetoothState() {
        let repository = BLEGarminRepository(createCentral: false)
        var states: [BluetoothState] = []
        let cancellable = repository.bluetoothState.sink { states.append($0) }

        repository.garminCentral(makeCentral(), didUpdateState: .poweredOn)

        #expect(states.last == .poweredOn)
        withExtendedLifetime(cancellable) {}
    }

    @Test
    func didUpdateStatePoweredOffResetsConnectionAndSync() {
        let repository = BLEGarminRepository(createCentral: false)
        repository.connect(to: GarminDevice(id: UUID(), name: "vívoactive 5"))
        repository.requestFileList()

        repository.garminCentral(makeCentral(), didUpdateState: .poweredOff)

        var connectionStates: [GarminConnectionState] = []
        let connectionCancellable = repository.connectionState.sink { connectionStates.append($0) }
        var syncStates: [GarminSyncState] = []
        let syncCancellable = repository.syncState.sink { syncStates.append($0) }
        #expect(connectionStates.last == .disconnected)
        #expect(syncStates.last == .idle)
        withExtendedLifetime(connectionCancellable) {}
        withExtendedLifetime(syncCancellable) {}
    }

    // MARK: - Scanning

    @Test
    func startScanningWhenBluetoothOffDoesNothing() {
        let repository = BLEGarminRepository(createCentral: false)
        var scanning: [Bool] = []
        let cancellable = repository.isScanning.sink { scanning.append($0) }

        repository.startScanning()

        #expect(scanning.last == false)
        withExtendedLifetime(cancellable) {}
    }

    @Test
    func startAndStopScanningWhenPoweredOn() {
        let repository = BLEGarminRepository(createCentral: false)
        repository.garminCentral(makeCentral(), didUpdateState: .poweredOn)
        var scanning: [Bool] = []
        let cancellable = repository.isScanning.sink { scanning.append($0) }

        repository.startScanning()
        #expect(scanning.last == true)

        repository.stopScanning()
        #expect(scanning.last == false)
        withExtendedLifetime(cancellable) {}
    }

    // MARK: - Discovery and connection

    @Test
    func didDiscoverAppendsUniqueDevices() {
        let repository = BLEGarminRepository(createCentral: false)
        let id = UUID()
        var devices: [[GarminDevice]] = []
        let cancellable = repository.discoveredDevices.sink { devices.append($0) }
        let discovered = DiscoveredGarminDevice(identifier: id, name: "vívoactive 5", rssi: -50)

        repository.garminCentral(makeCentral(), didDiscover: discovered)
        repository.garminCentral(makeCentral(), didDiscover: discovered)

        #expect(devices.last?.count == 1)
        #expect(devices.last?.first?.id == id)
        withExtendedLifetime(cancellable) {}
    }

    @Test
    func connectSetsConnectingState() {
        let repository = BLEGarminRepository(createCentral: false)
        var states: [GarminConnectionState] = []
        let cancellable = repository.connectionState.sink { states.append($0) }

        repository.connect(to: GarminDevice(id: UUID(), name: "vívoactive 5"))

        #expect(states.last == .connecting)
        withExtendedLifetime(cancellable) {}
    }

    @Test
    func didFailToConnectSetsErrorAndDisconnects() {
        let repository = BLEGarminRepository(createCentral: false)
        var errors: [String?] = []
        let errorCancellable = repository.errorMessage.sink { errors.append($0) }
        var states: [GarminConnectionState] = []
        let stateCancellable = repository.connectionState.sink { states.append($0) }
        let device = DiscoveredGarminDevice(identifier: UUID(), name: "vívoactive 5")

        repository.garminCentral(makeCentral(), didFailToConnect: device, error: nil)

        #expect(states.last == .disconnected)
        #expect(errors.last == "Failed to connect to vívoactive 5")
        withExtendedLifetime(errorCancellable) {}
        withExtendedLifetime(stateCancellable) {}
    }

    @Test
    func disconnectResetsConnectionState() {
        let repository = BLEGarminRepository(createCentral: false)
        repository.connect(to: GarminDevice(id: UUID(), name: "vívoactive 5"))

        repository.disconnect()

        var states: [GarminConnectionState] = []
        let cancellable = repository.connectionState.sink { states.append($0) }
        #expect(states.last == .disconnected)
        withExtendedLifetime(cancellable) {}
    }

    // MARK: - File list requests

    @Test
    func requestFileListQueuesUntilGFDIReady() {
        let repository = BLEGarminRepository(createCentral: false)
        var states: [GarminSyncState] = []
        let cancellable = repository.syncState.sink { states.append($0) }

        repository.requestFileList()

        #expect(states.last == .idle)
        withExtendedLifetime(cancellable) {}
    }

    @Test
    func requestFileListWhenReadySetsRequestingState() {
        let repository = makeRepositoryWithCommunicator()
        var states: [GarminSyncState] = []
        let cancellable = repository.syncState.sink { states.append($0) }

        repository.requestFileList()

        #expect(states.last == .requestingFileList)
        withExtendedLifetime(cancellable) {}
    }

    // MARK: - GFDI packet handling

    @Test
    func itemListResponsePopulatesDiscoveredFilesAndSyncState() {
        let repository = makeRepositoryWithCommunicator()
        var files: [[GarminSyncFile]] = []
        let filesCancellable = repository.discoveredFiles.sink { files.append($0) }
        var states: [GarminSyncState] = []
        let stateCancellable = repository.syncState.sink { states.append($0) }

        repository.handleGFIDPacket(
            makeFileListPacket(items: [makeItem(name: "Monitoring"), makeItem(name: "DeviceXml")])
        )

        #expect(files.last?.map(\.name) == ["Monitoring", "DeviceXml"])
        #expect(states.last == .fileListReceived(2))
        withExtendedLifetime(filesCancellable) {}
        withExtendedLifetime(stateCancellable) {}
    }

    @Test
    func chunkedProtobufMessagesAreReassembled() {
        let repository = makeRepositoryWithCommunicator()
        var files: [[GarminSyncFile]] = []
        let cancellable = repository.discoveredFiles.sink { files.append($0) }
        let (firstChunk, secondChunk) = makeChunkedPacket(item: makeItem(name: "Monitoring"), requestId: 7)

        repository.handleGFIDPacket(firstChunk)
        #expect(files.count == 1)

        repository.handleGFIDPacket(secondChunk)
        #expect(files.last?.map(\.name) == ["Monitoring"])
        withExtendedLifetime(cancellable) {}
    }

    @Test
    func itemAddedNotificationAppendsDiscoveredFiles() {
        let repository = makeRepositoryWithCommunicator()
        var files: [[GarminSyncFile]] = []
        let cancellable = repository.discoveredFiles.sink { files.append($0) }
        repository.handleGFIDPacket(makeFileListPacket(items: [makeItem(name: "Monitoring")]))

        repository.handleGFIDPacket(makeItemAddedPacket(item: makeItem(name: "DeviceXml")))

        #expect(files.last?.map(\.name) == ["Monitoring", "DeviceXml"])
        withExtendedLifetime(cancellable) {}
    }

    @Test
    func nonFileAccessServiceMessageIsIgnored() {
        let repository = makeRepositoryWithCommunicator()
        var files: [[GarminSyncFile]] = []
        let cancellable = repository.discoveredFiles.sink { files.append($0) }
        var smart = GDI_Proto_Smart_Smart()
        smart.coreService = GDI_Proto_Core_CoreService()
        let data = try? smart.serializedData()
        #expect(data != nil)
        guard let data else { return }
        let message = ProtobufMessage(
            garminMessage: .protobufResponse,
            requestId: 3,
            dataOffset: 0,
            totalProtobufLength: UInt32(data.count),
            messageBytes: [UInt8](data)
        )

        repository.handleGFIDPacket(message.packet)

        #expect(files.count == 1)
        withExtendedLifetime(cancellable) {}
    }

    @Test
    func invalidPacketIsIgnored() {
        let repository = makeRepositoryWithCommunicator()
        var files: [[GarminSyncFile]] = []
        let cancellable = repository.discoveredFiles.sink { files.append($0) }

        repository.handleGFIDPacket([0xFF, 0x00, 0x13])

        #expect(files.count == 1)
        withExtendedLifetime(cancellable) {}
    }

    // MARK: - Helpers

    private func makeRepositoryWithCommunicator() -> BLEGarminRepository {
        let repository = BLEGarminRepository(createCentral: false)
        let transport = StubCommunicatorTransport()
        repository.communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        repository.communicatorReady = true
        return repository
    }

    private func makeCentral() -> GarminBLECentral {
        GarminBLECentral(delegate: nil, onGFDIPacket: { _ in })
    }

    private func makeItem(name: String) -> GDI_Proto_FileAccess_ItemReference {
        var dataType = GDI_Proto_FileAccess_DataType()
        dataType.gdxmlString = name
        var item = GDI_Proto_FileAccess_ItemReference()
        item.dataType = dataType
        return item
    }

    private func makeSmartData(itemListWith items: [GDI_Proto_FileAccess_ItemReference]) throws -> Data {
        var listResponse = GDI_Proto_FileAccess_ItemListResponse()
        listResponse.items = items
        var service = GDI_Proto_FileAccess_Service()
        service.itemListResponse = listResponse
        var smart = GDI_Proto_Smart_Smart()
        smart.fileAccessService = service
        return try smart.serializedData()
    }

    private func makeFileListPacket(items: [GDI_Proto_FileAccess_ItemReference]) -> [UInt8] {
        guard let data = try? makeSmartData(itemListWith: items) else { return [] }
        let message = ProtobufMessage(
            garminMessage: .protobufResponse,
            requestId: 1,
            dataOffset: 0,
            totalProtobufLength: UInt32(data.count),
            messageBytes: [UInt8](data)
        )
        return message.packet
    }

    private func makeChunkedPacket(item: GDI_Proto_FileAccess_ItemReference, requestId: UInt16) -> ([UInt8], [UInt8]) {
        guard let data = try? makeSmartData(itemListWith: [item]) else { return ([], []) }
        let half = data.count / 2
        let first = ProtobufMessage(
            garminMessage: .protobufResponse,
            requestId: requestId,
            dataOffset: 0,
            totalProtobufLength: UInt32(data.count),
            messageBytes: [UInt8](data[..<half])
        )
        let second = ProtobufMessage(
            garminMessage: .protobufResponse,
            requestId: requestId,
            dataOffset: UInt32(half),
            totalProtobufLength: UInt32(data.count),
            messageBytes: [UInt8](data[half...])
        )
        return (first.packet, second.packet)
    }

    private func makeItemAddedPacket(item: GDI_Proto_FileAccess_ItemReference) -> [UInt8] {
        var notification = GDI_Proto_FileAccess_ItemAddedNotification()
        notification.items = [item]
        var service = GDI_Proto_FileAccess_Service()
        service.itemAddedNotification = notification
        var smart = GDI_Proto_Smart_Smart()
        smart.fileAccessService = service
        guard let data = try? smart.serializedData() else { return [] }
        let message = ProtobufMessage(
            garminMessage: .protobufResponse,
            requestId: 2,
            dataOffset: 0,
            totalProtobufLength: UInt32(data.count),
            messageBytes: [UInt8](data)
        )
        return message.packet
    }
}
