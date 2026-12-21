/*  Copyright (C) 2024-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Foundation
import GarminProtobuf
import SwiftProtobuf
import Testing
@testable import GarminCore

@Suite("Protobuf GFDI messages")
struct ProtobufMessageTests {
    @Test
    func outgoingCompleteMessageRoundTrips() throws {
        let message = ProtobufMessage(
            garminMessage: .protobufRequest,
            requestId: 7,
            dataOffset: 0,
            totalProtobufLength: 3,
            messageBytes: [0x01, 0x02, 0x03]
        )
        #expect(message.isComplete)
        #expect(!message.isChunked)

        let packet = try #require(message.outgoingMessage)
        let parsed = try #require(try GFDIParser.parseIncoming(packet) as? ProtobufMessage)
        #expect(parsed.garminMessage == .protobufRequest)
        #expect(parsed.requestId == 7)
        #expect(parsed.dataOffset == 0)
        #expect(parsed.totalProtobufLength == 3)
        #expect(parsed.protobufDataLength == 3)
        #expect(parsed.messageBytes == [0x01, 0x02, 0x03])
        #expect(parsed.isComplete)
        #expect(parsed.outgoingMessage == nil)
    }

    @Test
    func completeMessageAcksWithProtobufStatus() throws {
        let message = ProtobufMessage(
            garminMessage: .protobufRequest,
            requestId: 7,
            dataOffset: 0,
            totalProtobufLength: 3,
            messageBytes: [0x01, 0x02, 0x03],
            sendOutgoing: false
        )
        let ack = try #require(message.ackBytestream)
        let status = try #require(try GFDIParser.parseIncoming(ack) as? ProtobufStatusMessage)
        #expect(status.originalMessage == .protobufRequest)
        #expect(status.requestId == 7)
        #expect(status.dataOffset == 0)
        #expect(status.status == .ack)
        #expect(status.isOK)
    }

    @Test
    func chunkedMessageAcksWithProtobufStatus() throws {
        let message = ProtobufMessage(
            garminMessage: .protobufResponse,
            requestId: 42,
            dataOffset: 4,
            totalProtobufLength: 10,
            messageBytes: [0x01, 0x02, 0x03, 0x04, 0x05, 0x06],
            sendOutgoing: false
        )
        #expect(message.isChunked)
        #expect(!message.isComplete)

        let ack = try #require(message.ackBytestream)
        let status = try #require(try GFDIParser.parseIncoming(ack) as? ProtobufStatusMessage)
        #expect(status.originalMessage == .protobufResponse)
        #expect(status.requestId == 42)
        #expect(status.dataOffset == 4)
        #expect(status.chunkStatus == .kept)
        #expect(status.statusCode == .noError)
        #expect(status.isOK)
    }

    @Test
    func protobufStatusDispatchedFromResponse() throws {
        let status = ProtobufStatusMessage.acknowledgement(for: .protobufRequest, requestId: 9, dataOffset: 12)
        let parsed = try #require(try GFDIParser.parseIncoming(status.packet) as? ProtobufStatusMessage)
        #expect(parsed.originalMessage == .protobufRequest)
        #expect(parsed.requestId == 9)
        #expect(parsed.dataOffset == 12)
        #expect(parsed.sendOutgoing == false)
        #expect(parsed.outgoingMessage == nil)
    }

    @Test
    func genericAckForProtobufMessageIsNotParsedAsProtobufStatus() throws {
        let ack = GenericStatusMessage.acknowledgement(for: .protobufRequest)
        let parsed = try #require(try GFDIParser.parseIncoming(ack.packet) as? GenericStatusMessage)
        #expect(parsed.originalMessage == .protobufRequest)
        #expect(parsed.status == .ack)
    }

    @Test
    func genericStatusStillDispatchedForOtherMessages() throws {
        let status = GenericStatusMessage.acknowledgement(for: .deviceInformation)
        let parsed = try #require(try GFDIParser.parseIncoming(status.packet) as? GenericStatusMessage)
        #expect(parsed.originalMessage == .deviceInformation)
    }

    @Test
    func statusCodeLookup() {
        #expect(ProtobufStatusMessage.StatusCode(code: 0) == .noError)
        #expect(ProtobufStatusMessage.StatusCode(code: 200) == .protobufParseError)
        #expect(ProtobufStatusMessage.StatusCode(code: 202) == nil)
        #expect(ProtobufStatusMessage.ChunkStatus(code: 1) == .discarded)
        #expect(ProtobufStatusMessage.ChunkStatus(code: 2) == nil)
    }

    @Test
    func smartMessageRoundTripsThroughGFDI() throws {
        let smart = GDI_Proto_Smart_Smart.with { smart in
            smart.coreService = GDI_Proto_Core_CoreService.with { core in
                core.syncRequest = GDI_Proto_Core_SyncRequest.with { request in
                    request.useThisConnection = true
                }
            }
        }
        let data = try smart.serializedData()

        let message = ProtobufMessage(
            garminMessage: .protobufRequest,
            requestId: 1,
            dataOffset: 0,
            totalProtobufLength: UInt32(data.count),
            messageBytes: [UInt8](data)
        )
        let packet = try #require(message.outgoingMessage)
        let parsed = try #require(try GFDIParser.parseIncoming(packet) as? ProtobufMessage)
        let roundTripped = try GDI_Proto_Smart_Smart(serializedData: Data(parsed.messageBytes))
        #expect(roundTripped == smart)
        #expect(roundTripped.coreService.syncRequest.useThisConnection == true)
    }
}
