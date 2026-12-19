/*  Copyright (C) 2024-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Testing
@testable import GarminCore

@Suite("Device information message")
struct DeviceInformationMessageTests {
    private func bytes(_ hex: String) -> [UInt8] {
        var data = [UInt8]()
        data.reserveCapacity(hex.count / 2)
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            guard let byte = UInt8(hex[index..<next], radix: 16) else {
                Issue.record("Invalid hex byte in test fixture")
                return data
            }
            data.append(byte)
            index = next
        }
        return data
    }

    private let capturedDeviceInformation = "2C00A0139600310F684C1BCA840508020B496E7374696E63742032530849"
        + "6E7374696E6374023253000004B8"

    @Test
    func parsesCapturedInstinct2SPacket() throws {
        let message = try #require(try GFDIParser
            .parseIncoming(bytes(capturedDeviceInformation)) as? DeviceInformationMessage)
        #expect(message.garminMessage == .deviceInformation)
        #expect(message.protocolVersion == 150)
        #expect(message.productNumber == 3889)
        #expect(message.unitNumber == "3390786664")
        #expect(message.softwareVersion == 1412)
        #expect(message.softwareVersionString == "14.12")
        #expect(message.maxPacketSize == 520)
        #expect(message.bluetoothFriendlyName == "Instinct 2S")
        #expect(message.deviceName == "Instinct")
        #expect(message.deviceModel == "2S")
        #expect(message.classicAddress == nil)
    }

    @Test
    func ackIsGenericStatusAck() throws {
        let message = try #require(try GFDIParser
            .parseIncoming(bytes(capturedDeviceInformation)) as? DeviceInformationMessage)
        let ack = try #require(message.ackBytestream)
        let parsed = try #require(try GFDIParser.parseIncoming(ack) as? GenericStatusMessage)
        #expect(parsed.originalMessage == .deviceInformation)
        #expect(parsed.status == .ack)
    }

    @Test
    func parsesClassicAddress() throws {
        var writer = MessageWriter()
        writer.writeShort(150)
        writer.writeShort(3889)
        writer.writeInt(3390786664)
        writer.writeShort(1412)
        writer.writeShort(520)
        try writer.writeString("Instinct 2S")
        try writer.writeString("Instinct")
        try writer.writeString("2S")
        writer.writeByte(1)
        writer.writeBytes([0x11, 0x22, 0x33, 0x44, 0x55, 0x66])
        writer.writeBytes([0x01, 0x02, 0x03, 0x04, 0x05, 0x06])
        writer.writeByte(0)
        let packet = GFDIEnvelope.build(messageType: 5024, body: writer.bytes)

        let message = try #require(try GFDIParser.parseIncoming(packet) as? DeviceInformationMessage)
        #expect(message.classicAddress == "06:05:04:03:02:01")
    }

    @Test
    func replyPacketMatchesWireFormat() throws {
        let message = try #require(try GFDIParser
            .parseIncoming(bytes(capturedDeviceInformation)) as? DeviceInformationMessage)
        let reply = try message.makeReplyPacket(bluetoothName: "larj", manufacturer: "unknown", device: "XQ-CC72")

        var expectedBody = MessageWriter()
        expectedBody.writeShort(5024)
        expectedBody.writeByte(0)
        expectedBody.writeShort(DeviceInformationMessage.ourProtocolVersion)
        expectedBody.writeShort(DeviceInformationMessage.ourProductNumber)
        expectedBody.writeInt(DeviceInformationMessage.ourUnitNumber)
        expectedBody.writeShort(DeviceInformationMessage.ourSoftwareVersion)
        expectedBody.writeShort(DeviceInformationMessage.ourMaxPacketSize)
        try expectedBody.writeString("larj")
        try expectedBody.writeString("unknown")
        try expectedBody.writeString("XQ-CC72")
        expectedBody.writeByte(1)
        let expected = GFDIEnvelope.build(messageType: 5000, body: expectedBody.bytes)
        #expect(reply == expected)

        let parsed = try #require(try GFDIParser.parseIncoming(reply) as? GenericStatusMessage)
        #expect(parsed.originalMessage == .deviceInformation)
        #expect(parsed.status == .ack)
    }

    @Test
    func replyProtocolFlagsFollowIncomingProtocolVersion() throws {
        func replyFlags(protocolVersion: UInt16) throws -> UInt8 {
            let message = DeviceInformationMessage(
                garminMessage: .deviceInformation,
                protocolVersion: protocolVersion,
                productNumber: 3889,
                unitNumber: "1",
                softwareVersion: 1412,
                maxPacketSize: 520,
                bluetoothFriendlyName: "Instinct 2S",
                deviceName: "Instinct",
                deviceModel: "2S",
                classicAddress: nil
            )
            let reply = try message.makeReplyPacket(bluetoothName: "phone", manufacturer: "apple", device: "iphone")
            return reply[reply.count - 3]
        }

        #expect(try replyFlags(protocolVersion: 150) == 1)
        #expect(try replyFlags(protocolVersion: 250) == 0)
    }
}
