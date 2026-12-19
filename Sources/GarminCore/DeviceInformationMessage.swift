/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift port for garmin_sync_ios.

 This file is part of Gadgetbridge, ported under the terms of the
 GNU Affero General Public License as published by the Free Software
 Foundation, either version 3 of the License, or (at your option) any
 later version.

 This program is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU Affero General Public License for more details.

 You should have received a copy of the GNU Affero General Public License
 along with this program.  If not, see <https://www.gnu.org/licenses/>. */

import Foundation

public struct DeviceInformationMessage: GFDIMessage, Equatable, Sendable {
    public static let ourProtocolVersion: UInt16 = 150
    public static let ourProductNumber: UInt16 = 0xFFFF
    public static let ourUnitNumber: UInt32 = 0xFFFF_FFFF
    public static let ourSoftwareVersion: UInt16 = 7791
    public static let ourMaxPacketSize: UInt16 = 0xFFFF

    public let garminMessage: GarminMessageId?
    public let protocolVersion: UInt16
    public let productNumber: UInt16
    public let unitNumber: String
    public let softwareVersion: UInt16
    public let maxPacketSize: UInt16
    public let bluetoothFriendlyName: String
    public let deviceName: String
    public let deviceModel: String
    public let classicAddress: String?

    public init(
        garminMessage: GarminMessageId?,
        protocolVersion: UInt16,
        productNumber: UInt16,
        unitNumber: String,
        softwareVersion: UInt16,
        maxPacketSize: UInt16,
        bluetoothFriendlyName: String,
        deviceName: String,
        deviceModel: String,
        classicAddress: String?
    ) {
        self.garminMessage = garminMessage
        self.protocolVersion = protocolVersion
        self.productNumber = productNumber
        self.unitNumber = unitNumber
        self.softwareVersion = softwareVersion
        self.maxPacketSize = maxPacketSize
        self.bluetoothFriendlyName = bluetoothFriendlyName
        self.deviceName = deviceName
        self.deviceModel = deviceModel
        self.classicAddress = classicAddress
    }

    public var softwareVersionString: String {
        String(format: "%d.%02d", softwareVersion / 100, softwareVersion % 100)
    }

    public var ackBytestream: [UInt8]? {
        GenericStatusMessage.acknowledgement(for: .deviceInformation).packet
    }

    public func makeReplyPacket(bluetoothName: String, manufacturer: String, device: String) throws -> [UInt8] {
        let protocolFlags: UInt8 = protocolVersion / 100 == 1 ? 1 : 0
        var writer = MessageWriter()
        writer.writeShort(GarminMessageId.deviceInformation.rawValue)
        writer.writeByte(GFDIStatus.ack.rawValue)
        writer.writeShort(Self.ourProtocolVersion)
        writer.writeShort(Self.ourProductNumber)
        writer.writeInt(Self.ourUnitNumber)
        writer.writeShort(Self.ourSoftwareVersion)
        writer.writeShort(Self.ourMaxPacketSize)
        try writer.writeString(bluetoothName)
        try writer.writeString(manufacturer)
        try writer.writeString(device)
        writer.writeByte(protocolFlags)
        return GFDIEnvelope.build(messageType: GarminMessageId.response.rawValue, body: writer.bytes)
    }

    static func parseIncoming(_ reader: inout MessageReader) throws -> DeviceInformationMessage {
        let protocolVersion = try reader.readShort()
        let productNumber = try reader.readShort()
        let unitNumber = String(try reader.readInt())
        let softwareVersion = try reader.readShort()
        let maxPacketSize = try reader.readShort()
        let bluetoothFriendlyName = try reader.readString()
        let deviceName = try reader.readString()
        let deviceModel = try reader.readString()
        var classicAddress: String?
        if reader.remaining > 0 {
            let hasMac = try reader.readByte()
            if hasMac == 1 {
                _ = try reader.readBytes(6)
                let classicBytes = try reader.readBytes(6)
                classicAddress = String(
                    format: "%02X:%02X:%02X:%02X:%02X:%02X",
                    classicBytes[5], classicBytes[4], classicBytes[3],
                    classicBytes[2], classicBytes[1], classicBytes[0]
                )
            }
            if reader.remaining > 0 {
                _ = try reader.readByte()
            }
        }
        return DeviceInformationMessage(
            garminMessage: .deviceInformation,
            protocolVersion: protocolVersion,
            productNumber: productNumber,
            unitNumber: unitNumber,
            softwareVersion: softwareVersion,
            maxPacketSize: maxPacketSize,
            bluetoothFriendlyName: bluetoothFriendlyName,
            deviceName: deviceName,
            deviceModel: deviceModel,
            classicAddress: classicAddress
        )
    }
}
