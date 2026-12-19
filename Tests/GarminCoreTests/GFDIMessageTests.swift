/*  Copyright (C) 2024-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Testing
@testable import GarminCore

@Suite("GFDI envelope and parser")
struct GFDIMessageTests {
    private func bytes(_ hex: String) -> [UInt8] {
        var data = [UInt8]()
        data.reserveCapacity(hex.count / 2)
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            data.append(UInt8(hex[index..<next], radix: 16)!)
            index = next
        }
        return data
    }

    private let capturedDeviceInformation = "2C00A0139600310F684C1BCA840508020B496E7374696E637420325308496E7374696E6374023253000004B8"
    private let capturedDeviceInformationReply = "2b008813a013009600ffffffffffffa71fffff046c61726a07756e6b6e6f776e0758512d4343373201f9cf"

    @Test
    func parsesCapturedDeviceInformationEnvelope() throws {
        let envelope = try GFDIEnvelope.parse(bytes(capturedDeviceInformation))
        #expect(envelope.messageType == 5024)
        #expect(envelope.body.count == 38)
    }

    @Test
    func parsesCompressedMessageType() throws {
        var packet = bytes("0000138842")
        packet[0] = UInt8(packet.count + 2)
        let crc = ChecksumCalculator.computeCrc(packet)
        packet.append(UInt8(truncatingIfNeeded: crc))
        packet.append(UInt8(truncatingIfNeeded: crc >> 8))

        let envelope = try GFDIEnvelope.parse(packet)
        #expect(envelope.messageType == 5019)
        #expect(envelope.body == [0x42])
    }

    @Test
    func buildAndParseRoundTrip() throws {
        let body: [UInt8] = [0x01, 0x02, 0x03, 0xAA, 0xBB]
        let packet = GFDIEnvelope.build(messageType: GarminMessageId.deviceInformation.rawValue, body: body)
        #expect(packet.count == 4 + body.count + 2)
        #expect(packet[0] == UInt8(packet.count))
        #expect(packet[1] == 0)
        let envelope = try GFDIEnvelope.parse(packet)
        #expect(envelope.messageType == 5024)
        #expect(envelope.body == body)
    }

    @Test
    func shortPacketThrows() {
        #expect(throws: GFDIEnvelopeError.packetTooShort) { try GFDIEnvelope.parse([0x02, 0x00]) }
    }

    @Test
    func truncatedPacketWithValidLengthAndCrcThrows() {
        // 4-byte packet: length + type only, no room for a CRC. The attacker
        // stores the CRC of the length bytes in the type bytes so the
        // checksum check passes; the body slice would be packet[4..<2].
        var four = [UInt8]([0x04, 0x00, 0x00, 0x00])
        let crc4 = ChecksumCalculator.computeCrc([0x04, 0x00])
        four[2] = UInt8(truncatingIfNeeded: crc4)
        four[3] = UInt8(truncatingIfNeeded: crc4 >> 8)
        #expect(throws: GFDIEnvelopeError.packetTooShort) { try GFDIEnvelope.parse(four) }

        // 5-byte packet: one byte short of a valid empty-body envelope; the
        // body slice would be packet[4..<3].
        var five = [UInt8]([0x05, 0x00, 0x88, 0x00, 0x00])
        let crc5 = ChecksumCalculator.computeCrc([0x05, 0x00, 0x88])
        five[3] = UInt8(truncatingIfNeeded: crc5)
        five[4] = UInt8(truncatingIfNeeded: crc5 >> 8)
        #expect(throws: GFDIEnvelopeError.packetTooShort) { try GFDIEnvelope.parse(five) }
    }

    @Test
    func invalidLengthThrows() throws {
        var corrupted = bytes(capturedDeviceInformation)
        corrupted[0] = 0x2D
        #expect(throws: GFDIEnvelopeError.invalidLength(expected: 45, actual: 44)) { try GFDIEnvelope.parse(corrupted) }
    }

    @Test
    func crcMismatchThrows() throws {
        var corrupted = bytes(capturedDeviceInformation)
        corrupted[10] ^= 0xFF
        let computedCrc = ChecksumCalculator.computeCrc(Array(corrupted.dropLast(2)))
        #expect(throws: GFDIEnvelopeError.crcMismatch(expected: 0xB804, actual: computedCrc)) {
            try GFDIEnvelope.parse(corrupted)
        }
    }

    @Test
    func dispatchesDeviceInformation() throws {
        let message = try GFDIParser.parseIncoming(bytes(capturedDeviceInformation))
        #expect(message is DeviceInformationMessage)
        #expect(message.garminMessage == .deviceInformation)
    }

    @Test
    func dispatchesResponseToGenericStatus() throws {
        let message = try GFDIParser.parseIncoming(bytes(capturedDeviceInformationReply))
        let status = try #require(message as? GenericStatusMessage)
        #expect(status.garminMessage == .response)
        #expect(status.originalMessage == .deviceInformation)
        #expect(status.originalMessageId == 5024)
        #expect(status.status == .ack)
        #expect(status.sendOutgoing == false)
        #expect(status.outgoingMessage == nil)
    }

    @Test
    func knownButUnhandledTypeYieldsUnhandledMessageWithoutAck() throws {
        let packet = GFDIEnvelope.build(messageType: GarminMessageId.currentTimeRequest.rawValue, body: [0x01])
        let message = try GFDIParser.parseIncoming(packet)
        let unhandled = try #require(message as? UnhandledMessage)
        #expect(unhandled.garminMessage == .currentTimeRequest)
        #expect(unhandled.rawMessageType == 5052)
        #expect(unhandled.ackBytestream == nil)
    }

    @Test
    func unknownTypeYieldsUnhandledMessage() throws {
        let packet = GFDIEnvelope.build(messageType: 4999, body: [0x01])
        let message = try GFDIParser.parseIncoming(packet)
        let unhandled = try #require(message as? UnhandledMessage)
        #expect(unhandled.garminMessage == nil)
        #expect(unhandled.rawMessageType == 4999)
        #expect(unhandled.ackBytestream == nil)
    }

    @Test
    func truncatedBodyYieldsUnhandledMessage() throws {
        let packet = GFDIEnvelope.build(messageType: GarminMessageId.deviceInformation.rawValue, body: [0x96, 0x00])
        let message = try GFDIParser.parseIncoming(packet)
        let unhandled = try #require(message as? UnhandledMessage)
        #expect(unhandled.garminMessage == nil)
        #expect(unhandled.rawMessageType == 5024)
    }

    @Test
    func envelopeErrorPropagates() {
        #expect(throws: GFDIEnvelopeError.packetTooShort) { try GFDIParser.parseIncoming([0x01]) }
    }

    @Test
    func genericStatusAckPacketStructure() throws {
        let packet = GenericStatusMessage.acknowledgement(for: .deviceInformation).packet
        #expect(packet.count == 9)
        #expect(packet[0] == 9)
        #expect(packet[1] == 0)
        #expect(packet[2] == 0x88)
        #expect(packet[3] == 0x13)
        #expect(packet[4] == 0xA0)
        #expect(packet[5] == 0x13)
        #expect(packet[6] == 0x00)
        let message = try GFDIParser.parseIncoming(packet)
        let status = try #require(message as? GenericStatusMessage)
        #expect(status.originalMessage == .deviceInformation)
        #expect(status.status == .ack)
    }

    @Test
    func allMessageIdsAreUnique() {
        let ids = GarminMessageId.allCases.map(\.rawValue)
        #expect(Set(ids).count == ids.count)
    }

    @Test
    func messageIdLookup() {
        #expect(GarminMessageId(rawValue: 5024) == .deviceInformation)
        #expect(GarminMessageId(rawValue: 5001) == nil)
    }

    @Test
    func statusCodeLookup() {
        #expect(GFDIStatus(code: 0) == .ack)
        #expect(GFDIStatus(code: 5) == .lengthError)
        #expect(GFDIStatus(code: 6) == nil)
    }
}
