import Foundation
import GarminCore
import GarminProtobuf
import Testing
@testable import GarminSyncIos

@MainActor
struct BLEGarminRepositoryGFDITests {
    @Test
    func itemListResponsePopulatesDiscoveredFilesAndSyncState() {
        let repository = BLEGarminRepositoryTestHelpers.makeRepositoryWithCommunicator()
        var files: [[GarminSyncFile]] = []
        let filesCancellable = repository.discoveredFiles.sink { files.append($0) }
        var states: [GarminSyncState] = []
        let stateCancellable = repository.syncState.sink { states.append($0) }

        repository.handleGFIDPacket(
            BLEGarminRepositoryTestHelpers.makeFileListPacket(
                items: [
                    BLEGarminRepositoryTestHelpers.makeItem(name: "Monitoring"),
                    BLEGarminRepositoryTestHelpers.makeItem(name: "DeviceXml"),
                ]
            )
        )

        #expect(files.last?.map(\.name) == ["Monitoring", "DeviceXml"])
        #expect(states.last == .fileListReceived(2))
        withExtendedLifetime(filesCancellable) {}
        withExtendedLifetime(stateCancellable) {}
    }

    @Test
    func chunkedProtobufMessagesAreReassembled() {
        let repository = BLEGarminRepositoryTestHelpers.makeRepositoryWithCommunicator()
        var files: [[GarminSyncFile]] = []
        let cancellable = repository.discoveredFiles.sink { files.append($0) }
        let (firstChunk, secondChunk) = BLEGarminRepositoryTestHelpers.makeChunkedPacket(
            item: BLEGarminRepositoryTestHelpers.makeItem(name: "Monitoring"),
            requestId: 7
        )

        repository.handleGFIDPacket(firstChunk)
        #expect(files.count == 1)

        repository.handleGFIDPacket(secondChunk)
        #expect(files.last?.map(\.name) == ["Monitoring"])
        withExtendedLifetime(cancellable) {}
    }

    @Test
    func itemAddedNotificationAppendsDiscoveredFiles() {
        let repository = BLEGarminRepositoryTestHelpers.makeRepositoryWithCommunicator()
        var files: [[GarminSyncFile]] = []
        let cancellable = repository.discoveredFiles.sink { files.append($0) }
        repository.handleGFIDPacket(
            BLEGarminRepositoryTestHelpers.makeFileListPacket(
                items: [BLEGarminRepositoryTestHelpers.makeItem(name: "Monitoring")]
            )
        )

        repository.handleGFIDPacket(
            BLEGarminRepositoryTestHelpers.makeItemAddedPacket(
                item: BLEGarminRepositoryTestHelpers.makeItem(name: "DeviceXml")
            )
        )

        #expect(files.last?.map(\.name) == ["Monitoring", "DeviceXml"])
        withExtendedLifetime(cancellable) {}
    }

    @Test
    func nonFileAccessServiceMessageIsIgnored() {
        let repository = BLEGarminRepositoryTestHelpers.makeRepositoryWithCommunicator()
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
        let repository = BLEGarminRepositoryTestHelpers.makeRepositoryWithCommunicator()
        var files: [[GarminSyncFile]] = []
        let cancellable = repository.discoveredFiles.sink { files.append($0) }

        repository.handleGFIDPacket([0xFF, 0x00, 0x13])

        #expect(files.count == 1)
        withExtendedLifetime(cancellable) {}
    }
}
