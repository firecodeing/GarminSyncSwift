/*  Copyright (C) 2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Foundation
import Testing
@testable import GarminCore

@Suite("Legacy sync start messages")
struct LegacySyncStartMessageTests {
    // MARK: - Outgoing packets (FilterMessage, SupportedFileTypesMessage)

    @Test
    func filterMessagePacketMatchesAndroidWireFormat() throws {
        let message = FilterMessage(filterType: .onlyNew)
        let packet = try #require(message.outgoingMessage)

        // Android: [length(2), 5007(2), filterType(1), crc(2)].
        let envelope = try GFDIEnvelope.parse(packet)
        #expect(envelope.messageType == GarminMessageId.filter.rawValue)
        #expect(envelope.body == [FilterMessage.FilterType.onlyNew.rawValue])
    }

    @Test
    func filterMessageFilterTypeRawValuesMatchAndroidOrdinals() {
        #expect(FilterMessage.FilterType.allFiles.rawValue == 0)
        #expect(FilterMessage.FilterType.default.rawValue == 1)
        #expect(FilterMessage.FilterType.unknown2.rawValue == 2)
        #expect(FilterMessage.FilterType.onlyNew.rawValue == 3)
    }

    @Test
    func supportedFileTypesMessagePacketHasEmptyBody() throws {
        let message = SupportedFileTypesMessage()
        let packet = try #require(message.outgoingMessage)

        // Android: [length(2), 5031(2), crc(2)] — no body.
        let envelope = try GFDIEnvelope.parse(packet)
        #expect(envelope.messageType == GarminMessageId.supportedFileTypesRequest.rawValue)
        #expect(envelope.body.isEmpty)
    }

    // MARK: - FilterStatusMessage parsing (incl. compatibility fix)

    @Test
    func filterStatusAckParsesStatusAndUnk() throws {
        let packet = responsePacket(originalMessage: .filter, body: [GFDIStatus.ack.rawValue, 0x07])

        let message = try #require(try GFDIParser.parseIncoming(packet) as? FilterStatusMessage)
        #expect(message.originalMessage == .filter)
        #expect(message.status == .ack)
        #expect(message.unk == 0x07)
    }

    @Test
    func filterStatusNonAckAppliesCompatibilityFix() throws {
        // On a non-ACK status the trailing byte is not consumed and unk is 1.
        let packet = responsePacket(originalMessage: .filter, body: [GFDIStatus.nak.rawValue, 0x07])

        let message = try #require(try GFDIParser.parseIncoming(packet) as? FilterStatusMessage)
        #expect(message.status == .nak)
        #expect(message.unk == 1)
    }

    // MARK: - SupportedFileTypesStatusMessage parsing (incl. compatibility fix)

    @Test
    func supportedFileTypesStatusAckParsesEntries() throws {
        var writer = MessageWriter()
        writer.writeByte(GFDIStatus.ack.rawValue)
        writer.writeByte(2) // type count
        writer.writeByte(128)
        writer.writeByte(4)
        try writer.writeString("FIT_TYPE_4")
        writer.writeByte(255)
        writer.writeByte(246)
        try writer.writeString("GOLF_SCORECARD")
        let packet = responsePacket(originalMessage: .supportedFileTypesRequest, body: writer.bytes)

        let message = try #require(
            try GFDIParser.parseIncoming(packet) as? SupportedFileTypesStatusMessage
        )
        #expect(message.status == .ack)
        #expect(message.fileTypes.count == 2)
        #expect(message.fileTypes[0].dataType == 128)
        #expect(message.fileTypes[0].subType == 4)
        #expect(message.fileTypes[0].typeName == "FIT_TYPE_4")
        #expect(message.fileTypes[1].typeName == "GOLF_SCORECARD")
    }

    @Test
    func supportedFileTypesStatusSkipsUnknownTypes() throws {
        var writer = MessageWriter()
        writer.writeByte(GFDIStatus.ack.rawValue)
        writer.writeByte(2) // type count
        writer.writeByte(200) // unknown data type
        writer.writeByte(1)
        try writer.writeString("UNKNOWN_TYPE")
        writer.writeByte(128)
        writer.writeByte(4)
        try writer.writeString("FIT_TYPE_4")
        let packet = responsePacket(originalMessage: .supportedFileTypesRequest, body: writer.bytes)

        let message = try #require(
            try GFDIParser.parseIncoming(packet) as? SupportedFileTypesStatusMessage
        )
        #expect(message.fileTypes.count == 1)
        #expect(message.fileTypes[0].typeName == "FIT_TYPE_4")
    }

    @Test
    func supportedFileTypesStatusNonAckAppliesCompatibilityFix() throws {
        // On a non-ACK status the official client assumes FIT_TYPE_4 and
        // FIT_TYPE_36 support and continues.
        let packet = responsePacket(originalMessage: .supportedFileTypesRequest, body: [GFDIStatus.nak.rawValue])

        let message = try #require(
            try GFDIParser.parseIncoming(packet) as? SupportedFileTypesStatusMessage
        )
        #expect(message.status == .nak)
        #expect(message.fileTypes.count == 2)
        #expect(message.fileTypes[0].typeName == "FIT_TYPE_4")
        #expect(message.fileTypes[1].typeName == "FIT_TYPE_36")
    }

    // MARK: - Helpers

    /// Builds a RESPONSE packet whose body starts with the original message
    /// id, followed by `body`.
    private func responsePacket(originalMessage: GarminMessageId, body: [UInt8]) -> [UInt8] {
        var writer = MessageWriter()
        writer.writeShort(originalMessage.rawValue)
        writer.writeBytes(body)
        return GFDIEnvelope.build(messageType: GarminMessageId.response.rawValue, body: writer.bytes)
    }
}
