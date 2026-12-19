/*  Copyright (C) 2024-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Foundation
import Testing
@testable import GarminCore

@Suite("Auth negotiation messages")
struct AuthNegotiationMessageTests {
    @Test
    func parsesIncomingAuthNegotiation() throws {
        let packet = GFDIEnvelope.build(
            messageType: GarminMessageId.authNegotiation.rawValue,
            body: [0x2A, 0x03, 0x00, 0x00, 0x00]
        )
        let message = try #require(try GFDIParser.parseIncoming(packet) as? AuthNegotiationMessage)
        #expect(message.garminMessage == .authNegotiation)
        #expect(message.unknown == 0x2A)
        #expect(message.requestedFlags == [.unk00000001, .unk00000010])
        #expect(message.outgoingMessage == nil)
        #expect(message.statusMessage.status == .ack)
        #expect(message.statusMessage.negotiationStatus == .guessOK)
        #expect(message.statusMessage.flags == [.unk00000001, .unk00000010])
        #expect(message.statusMessage.sendOutgoing)
    }

    @Test
    func statusReplyRoundTripsThroughParser() throws {
        let packet = GFDIEnvelope.build(
            messageType: GarminMessageId.authNegotiation.rawValue,
            body: [0x00, 0x00, 0x00, 0x00, 0x00]
        )
        let message = try #require(try GFDIParser.parseIncoming(packet) as? AuthNegotiationMessage)
        let ack = try #require(message.ackBytestream)

        var writer = MessageWriter()
        writer.writeShort(GarminMessageId.authNegotiation.rawValue)
        writer.writeByte(GFDIStatus.ack.rawValue)
        writer.writeByte(AuthNegotiationStatus.guessOK.rawValue)
        writer.writeByte(0x00)
        writer.writeInt(0x00)
        let expected = GFDIEnvelope.build(messageType: GarminMessageId.response.rawValue, body: writer.bytes)
        #expect(ack == expected)

        let status = try #require(try GFDIParser.parseIncoming(ack) as? AuthNegotiationStatusMessage)
        #expect(status.garminMessage == .response)
        #expect(status.originalMessage == .authNegotiation)
        #expect(status.status == .ack)
        #expect(status.negotiationStatus == .guessOK)
        #expect(status.unknown == 0x00)
        #expect(status.flags.isEmpty)
        #expect(status.outgoingMessage == nil)
    }

    @Test
    func parsesIncomingGuessKOStatus() throws {
        var writer = MessageWriter()
        writer.writeShort(GarminMessageId.authNegotiation.rawValue)
        writer.writeByte(GFDIStatus.nak.rawValue)
        writer.writeByte(AuthNegotiationStatus.guessKO.rawValue)
        writer.writeByte(0x55)
        writer.writeInt(0x00000080)
        let packet = GFDIEnvelope.build(messageType: GarminMessageId.response.rawValue, body: writer.bytes)

        let status = try #require(try GFDIParser.parseIncoming(packet) as? AuthNegotiationStatusMessage)
        #expect(status.status == .nak)
        #expect(status.negotiationStatus == .guessKO)
        #expect(status.unknown == 0x55)
        #expect(status.flags == .unk10000000)
        #expect(status.outgoingMessage == nil)
    }

    @Test
    func unknownNegotiationStatusYieldsUnhandledMessage() throws {
        var writer = MessageWriter()
        writer.writeShort(GarminMessageId.authNegotiation.rawValue)
        writer.writeByte(GFDIStatus.ack.rawValue)
        writer.writeByte(0xFF)
        writer.writeByte(0x00)
        writer.writeInt(0x00)
        let packet = GFDIEnvelope.build(messageType: GarminMessageId.response.rawValue, body: writer.bytes)

        let message = try #require(try GFDIParser.parseIncoming(packet) as? UnhandledMessage)
        #expect(message.garminMessage == nil)
        #expect(message.rawMessageType == GarminMessageId.response.rawValue)
    }

    @Test
    func unknownStatusCodeYieldsUnhandledMessage() throws {
        var writer = MessageWriter()
        writer.writeShort(GarminMessageId.authNegotiation.rawValue)
        writer.writeByte(0xAB)
        writer.writeByte(AuthNegotiationStatus.guessOK.rawValue)
        writer.writeByte(0x00)
        writer.writeInt(0x00)
        let packet = GFDIEnvelope.build(messageType: GarminMessageId.response.rawValue, body: writer.bytes)

        let message = try #require(try GFDIParser.parseIncoming(packet) as? UnhandledMessage)
        #expect(message.garminMessage == nil)
        #expect(message.rawMessageType == GarminMessageId.response.rawValue)
    }
}
