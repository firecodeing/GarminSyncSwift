import BLEKit
import Foundation
import GarminCore
import GarminProtobuf
@testable import GarminSyncIos

@MainActor
enum BLEGarminRepositoryTestHelpers {
    static func makeRepositoryWithCommunicator() -> BLEGarminRepository {
        let repository = BLEGarminRepository(createCentral: false)
        let transport = StubCommunicatorTransport()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        let rxUUID = GarminML.receiveCharacteristics[0]
        let txUUID = GarminML.transmitCharacteristics[0]
        let discovered = DiscoveredMLCharacteristics(notifiable: [rxUUID], writable: [txUUID])
        communicator.start(discovered: discovered)
        // Simulate GFDI register response: handle=0, type=registerMLResp, clientID=2, service=gfdi, status=0, handle=2
        var writer = MessageWriter()
        writer.writeByte(HandleRequestType.registerMLResp.rawValue)
        writer.writeLong(HandleManagementMessage.clientID)
        writer.writeShort(CommunicatorService.gfdi.rawValue)
        writer.writeByte(0)
        writer.writeByte(2)
        communicator.didReceive(from: rxUUID, [0x00] + writer.bytes)
        repository.communicator = communicator
        repository.communicatorReady = true
        return repository
    }

    static func makeCentral() -> GarminBLECentral {
        GarminBLECentral(delegate: nil, onGFDIPacket: { _ in })
    }

    static func makeItem(name: String) -> GDI_Proto_FileAccess_ItemReference {
        var dataType = GDI_Proto_FileAccess_DataType()
        dataType.gdxmlString = name
        var item = GDI_Proto_FileAccess_ItemReference()
        item.dataType = dataType
        return item
    }

    static func makeSmartData(itemListWith items: [GDI_Proto_FileAccess_ItemReference]) throws -> Data {
        var listResponse = GDI_Proto_FileAccess_ItemListResponse()
        listResponse.items = items
        var service = GDI_Proto_FileAccess_Service()
        service.itemListResponse = listResponse
        var smart = GDI_Proto_Smart_Smart()
        smart.fileAccessService = service
        return try smart.serializedData()
    }

    static func makeFileListPacket(items: [GDI_Proto_FileAccess_ItemReference]) -> [UInt8] {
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

    static func makeChunkedPacket(
        item: GDI_Proto_FileAccess_ItemReference,
        requestId: UInt16
    ) -> ([UInt8], [UInt8]) {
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

    static func makeItemAddedPacket(item: GDI_Proto_FileAccess_ItemReference) -> [UInt8] {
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
