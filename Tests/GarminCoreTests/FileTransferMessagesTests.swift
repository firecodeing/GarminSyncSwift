/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Foundation
import Testing
@testable import GarminCore

@Suite("File transfer messages")
struct FileTransferMessagesTests {
    @Test
    func downloadRequestPacketMatchesWireFormat() throws {
        let request = DownloadRequestMessage(
            fileIndex: 42,
            dataSize: 1234,
            requestType: .new
        )
        let packet = try #require(request.outgoingMessage)
        let (messageType, body) = try GFDIEnvelope.parse(packet)

        var expected = MessageWriter()
        expected.writeShort(GarminMessageId.downloadRequest.rawValue)
        expected.writeShort(42)
        expected.writeInt(0)
        expected.writeByte(DownloadRequestType.new.rawValue)
        expected.writeShort(0)
        expected.writeInt(1234)
        expected.writeByte(0)

        #expect(messageType == GarminMessageId.downloadRequest.rawValue)
        #expect(body == expected.bytes)
    }

    @Test
    func downloadRequestStatusParsesWithMaxFileSize() throws {
        let packet = GFDIEnvelope.build(messageType: GarminMessageId.response.rawValue, body: [
            0x8A, 0x13, 0x00, 0x00, 0x39, 0x30, 0x00, 0x00,
        ])
        let status = try #require(try GFDIParser.parseIncoming(packet) as? DownloadRequestStatusMessage)
        #expect(status.garminMessage == .response)
        #expect(status.originalMessage == .downloadRequest)
        #expect(status.status == .ack)
        #expect(status.downloadStatus == .ok)
        #expect(status.maxFileSize == 12345)
        #expect(status.canProceed)
    }

    @Test
    func downloadRequestStatusNotOkDoesNotProceed() throws {
        let packet = GFDIEnvelope.build(messageType: GarminMessageId.response.rawValue, body: [
            0x8A, 0x13, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00,
        ])
        let status = try #require(try GFDIParser.parseIncoming(packet) as? DownloadRequestStatusMessage)
        #expect(status.downloadStatus == .indexNotFound)
        #expect(!status.canProceed)
    }

    @Test
    func shortNakResponseFallsBackToGenericStatus() throws {
        let packet = GFDIEnvelope.build(messageType: GarminMessageId.response.rawValue, body: [
            0x0A, 0x13, 0x01,
        ])
        let status = try #require(try GFDIParser.parseIncoming(packet) as? GenericStatusMessage)
        #expect(status.status == .nak)
    }

    @Test
    func fileTransferDataIncomingParsesAndAcksNextOffset() throws {
        var writer = MessageWriter()
        writer.writeByte(0)
        writer.writeShort(0xBEEF)
        writer.writeInt(10)
        writer.writeBytes([0x01, 0x02, 0x03])
        let packet = GFDIEnvelope.build(messageType: GarminMessageId.fileTransferData.rawValue, body: writer.bytes)

        let message = try #require(try GFDIParser.parseIncoming(packet) as? FileTransferDataMessage)
        #expect(message.garminMessage == .fileTransferData)
        #expect(message.payload == [0x01, 0x02, 0x03])
        #expect(message.dataOffset == 10)
        #expect(message.crc == 0xBEEF)
        #expect(message.outgoingMessage == nil)

        let ack = try #require(message.ackBytestream)
        let ackPacket = FileTransferDataStatusMessage.acknowledgement(dataOffset: 13).packet
        #expect(ack == ackPacket)
    }

    @Test
    func fileTransferDataOutgoingPacketMatchesWireFormat() throws {
        let chunk = FileTransferDataMessage(payload: [0xAA, 0xBB], dataOffset: 7, crc: 0x1234)
        let packet = try #require(chunk.outgoingMessage)
        let (messageType, body) = try GFDIEnvelope.parse(packet)

        var expected = MessageWriter()
        expected.writeShort(GarminMessageId.fileTransferData.rawValue)
        expected.writeByte(0)
        expected.writeShort(0x1234)
        expected.writeInt(7)
        expected.writeBytes([0xAA, 0xBB])

        #expect(messageType == GarminMessageId.fileTransferData.rawValue)
        #expect(body == expected.bytes)
        #expect(chunk.ackBytestream == nil)
    }

    @Test
    func fileTransferDataStatusRoundTripsThroughParser() throws {
        let ack = FileTransferDataStatusMessage.acknowledgement(dataOffset: 375)
        let parsed = try #require(try GFDIParser.parseIncoming(ack.packet) as? FileTransferDataStatusMessage)
        #expect(parsed.originalMessage == .fileTransferData)
        #expect(parsed.status == .ack)
        #expect(parsed.transferStatus == .ok)
        #expect(parsed.dataOffset == 375)
        #expect(parsed.canProceed)
        #expect(parsed.outgoingMessage == nil)

        var writer = MessageWriter()
        writer.writeShort(GarminMessageId.fileTransferData.rawValue)
        writer.writeByte(GFDIStatus.ack.rawValue)
        writer.writeByte(TransferStatus.crcMismatch.rawValue)
        writer.writeInt(100)
        let packet = GFDIEnvelope.build(messageType: GarminMessageId.response.rawValue, body: writer.bytes)
        let failure = try #require(try GFDIParser.parseIncoming(packet) as? FileTransferDataStatusMessage)
        #expect(!failure.canProceed)
    }

    @Test
    func fileAvailableParsesDirectoryEntry() throws {
        var writer = MessageWriter()
        writer.writeShort(0x0011)
        writer.writeByte(128)
        writer.writeByte(4)
        writer.writeShort(0x0022)
        writer.writeByte(0x33)
        writer.writeByte(0x44)
        writer.writeInt(0x0000_0100)
        writer.writeInt(GarminTimeUtils.dateToGarminTimestamp(date))
        let packet = GFDIEnvelope.build(messageType: GarminMessageId.fileAvailable.rawValue, body: writer.bytes)

        let message = try #require(try GFDIParser.parseIncoming(packet) as? FileAvailableMessage)
        #expect(message.garminMessage == .fileAvailable)
        #expect(message.directoryEntry.fileIndex == 0x0011)
        #expect(message.directoryEntry.filetype == .activity)
        #expect(message.directoryEntry.fileNumber == 0x0022)
        #expect(message.directoryEntry.specificFlags == 0x33)
        #expect(message.directoryEntry.fileFlags == 0x44)
        #expect(message.directoryEntry.fileSize == 256)
        #expect(message.directoryEntry.fileDate == date)
        #expect(message.ackBytestream == GenericStatusMessage.acknowledgement(for: .fileAvailable).packet)
    }

    @Test
    func fileAvailableWithUnknownTypeYieldsNilFiletype() throws {
        var writer = MessageWriter()
        writer.writeShort(1)
        writer.writeByte(200)
        writer.writeByte(9)
        writer.writeShort(0)
        writer.writeByte(0)
        writer.writeByte(0)
        writer.writeInt(10)
        writer.writeInt(0)
        let packet = GFDIEnvelope.build(messageType: GarminMessageId.fileAvailable.rawValue, body: writer.bytes)

        let message = try #require(try GFDIParser.parseIncoming(packet) as? FileAvailableMessage)
        #expect(message.directoryEntry.filetype == nil)
    }

    @Test
    func createFilePacketMatchesWireFormat() throws {
        let create = CreateFileMessage(fileSize: 999, filetype: .activity)
        let packet = try #require(create.outgoingMessage)
        let (messageType, body) = try GFDIEnvelope.parse(packet)

        var expected = MessageWriter()
        expected.writeShort(GarminMessageId.createFile.rawValue)
        expected.writeInt(999)
        expected.writeByte(128)
        expected.writeByte(4)
        expected.writeShort(0)
        expected.writeByte(0)
        expected.writeByte(0)
        expected.writeShort(0xFFFF)
        expected.writeShort(0)
        expected.writeLong(0)

        #expect(messageType == GarminMessageId.createFile.rawValue)
        #expect(body == expected.bytes)
    }

    @Test
    func createFileIncomingParsesFilesizeAndType() throws {
        var writer = MessageWriter()
        writer.writeInt(2048)
        writer.writeByte(128)
        writer.writeByte(32)
        writer.writeShort(0x0007)
        writer.writeByte(0)
        writer.writeByte(0)
        writer.writeShort(0xFFFF)
        try writer.writeString("")
        let packet = GFDIEnvelope.build(messageType: GarminMessageId.createFile.rawValue, body: writer.bytes)

        let message = try #require(try GFDIParser.parseIncoming(packet) as? CreateFileMessage)
        #expect(message.fileSize == 2048)
        #expect(message.filetype == .monitor)
        #expect(message.outgoingMessage == nil)
    }

    @Test
    func createFileStatusParsesAndRoundTrips() throws {
        var writer = MessageWriter()
        writer.writeShort(GarminMessageId.createFile.rawValue)
        writer.writeByte(GFDIStatus.ack.rawValue)
        writer.writeByte(CreateFileStatus.ok.rawValue)
        writer.writeShort(7)
        writer.writeByte(128)
        writer.writeByte(4)
        writer.writeShort(0x0102)
        let packet = GFDIEnvelope.build(messageType: GarminMessageId.response.rawValue, body: writer.bytes)

        let status = try #require(try GFDIParser.parseIncoming(packet) as? CreateFileStatusMessage)
        #expect(status.originalMessage == .createFile)
        #expect(status.createStatus == .ok)
        #expect(status.fileIndex == 7)
        #expect(status.filetype == .activity)
        #expect(status.fileNumber == 0x0102)
        #expect(status.canProceed)
    }

    @Test
    func uploadRequestPacketMatchesWireFormat() throws {
        let request = UploadRequestMessage(fileIndex: 9, size: 500)
        let packet = try #require(request.outgoingMessage)
        let (messageType, body) = try GFDIEnvelope.parse(packet)

        var expected = MessageWriter()
        expected.writeShort(GarminMessageId.uploadRequest.rawValue)
        expected.writeShort(9)
        expected.writeInt(500)
        expected.writeInt(0)
        expected.writeShort(0)

        #expect(messageType == GarminMessageId.uploadRequest.rawValue)
        #expect(body == expected.bytes)
    }

    @Test
    func uploadRequestStatusParses() throws {
        var writer = MessageWriter()
        writer.writeShort(GarminMessageId.uploadRequest.rawValue)
        writer.writeByte(GFDIStatus.ack.rawValue)
        writer.writeByte(UploadStatus.ok.rawValue)
        writer.writeInt(0)
        writer.writeInt(4096)
        writer.writeShort(0xCAFE)
        let packet = GFDIEnvelope.build(messageType: GarminMessageId.response.rawValue, body: writer.bytes)

        let status = try #require(try GFDIParser.parseIncoming(packet) as? UploadRequestStatusMessage)
        #expect(status.uploadStatus == .ok)
        #expect(status.dataOffset == 0)
        #expect(status.maxFileSize == 4096)
        #expect(status.crcSeed == 0xCAFE)
        #expect(status.canProceed)
    }

    @Test
    func setFileFlagsPacketAndStatusRoundTrip() throws {
        let message = SetFileFlagsMessage(fileIndex: 0x0021, flags: [.archive, .erase])
        let packet = try #require(message.outgoingMessage)
        let (messageType, body) = try GFDIEnvelope.parse(packet)

        var expected = MessageWriter()
        expected.writeShort(GarminMessageId.setFileFlag.rawValue)
        expected.writeShort(0x0021)
        expected.writeByte(FileFlags.archive.rawValue | FileFlags.erase.rawValue)

        #expect(messageType == GarminMessageId.setFileFlag.rawValue)
        #expect(body == expected.bytes)

        var statusWriter = MessageWriter()
        statusWriter.writeShort(GarminMessageId.setFileFlag.rawValue)
        statusWriter.writeByte(GFDIStatus.ack.rawValue)
        statusWriter.writeByte(FlagsStatus.applied.rawValue)
        statusWriter.writeShort(0x0020)
        statusWriter.writeByte(0x30)
        let statusPacket = GFDIEnvelope.build(messageType: GarminMessageId.response.rawValue, body: statusWriter.bytes)
        let status = try #require(try GFDIParser.parseIncoming(statusPacket) as? SetFileFlagsStatusMessage)
        #expect(status.flagsStatus == .applied)
        #expect(status.fileIdentifier == 0x0021)
        #expect(status.fileFlags == [.archive, .erase])
    }

    @Test
    func systemEventSyncCompletePacket() throws {
        let message = SystemEventMessage(eventType: .syncComplete, value: nil)
        let packet = try #require(message.outgoingMessage)
        let (messageType, body) = try GFDIEnvelope.parse(packet)

        var expected = MessageWriter()
        expected.writeShort(GarminMessageId.systemEvent.rawValue)
        expected.writeByte(SystemEventType.syncComplete.rawValue)
        expected.writeByte(0)

        #expect(messageType == GarminMessageId.systemEvent.rawValue)
        #expect(body == expected.bytes)
    }

    @Test
    func synchronizationParsesBitmaskAndDecidesProceed() throws {
        var writer = MessageWriter()
        writer.writeByte(SynchronizationType.automatic.rawValue)
        writer.writeByte(8)
        writer.writeLong(1 << 5)
        let packet = GFDIEnvelope.build(messageType: GarminMessageId.synchronization.rawValue, body: writer.bytes)

        let message = try #require(try GFDIParser.parseIncoming(packet) as? SynchronizationMessage)
        #expect(message.garminMessage == .synchronization)
        #expect(message.synchronizationType == .automatic)
        #expect(message.syncBitmask == 1 << 5)
        #expect(message.shouldProceed)
        #expect(message.ackBytestream == GenericStatusMessage.acknowledgement(for: .synchronization).packet)
    }

    @Test
    func synchronizationManualTypeAlwaysProceeds() throws {
        var writer = MessageWriter()
        writer.writeByte(SynchronizationType.manual.rawValue)
        writer.writeByte(4)
        writer.writeInt(0)
        let packet = GFDIEnvelope.build(messageType: GarminMessageId.synchronization.rawValue, body: writer.bytes)

        let message = try #require(try GFDIParser.parseIncoming(packet) as? SynchronizationMessage)
        #expect(message.shouldProceed)
    }

    @Test
    func synchronizationWithIrrelevantBitmaskDoesNotProceed() throws {
        var writer = MessageWriter()
        writer.writeByte(SynchronizationType.automatic.rawValue)
        writer.writeByte(4)
        writer.writeInt(1 << 0)
        let packet = GFDIEnvelope.build(messageType: GarminMessageId.synchronization.rawValue, body: writer.bytes)

        let message = try #require(try GFDIParser.parseIncoming(packet) as? SynchronizationMessage)
        #expect(!message.shouldProceed)
    }

    @Test
    func synchronizationWithInvalidSizeYieldsUnhandled() throws {
        var writer = MessageWriter()
        writer.writeByte(SynchronizationType.automatic.rawValue)
        writer.writeByte(2)
        writer.writeShort(0)
        let packet = GFDIEnvelope.build(messageType: GarminMessageId.synchronization.rawValue, body: writer.bytes)

        let message = try GFDIParser.parseIncoming(packet)
        #expect(message is UnhandledMessage)
    }

    @Test
    func garminTimestampConversion() {
        #expect(GarminTimeUtils.garminTimestampToDate(0) == nil)
        #expect(GarminTimeUtils.garminTimestampToDate(1) == Date(timeIntervalSince1970: 631_065_601))
        #expect(GarminTimeUtils.dateToGarminTimestamp(Date(timeIntervalSince1970: 631_065_601)) == 1)
    }

    private var date: Date {
        Date(timeIntervalSince1970: 1_700_000_000)
    }
}
