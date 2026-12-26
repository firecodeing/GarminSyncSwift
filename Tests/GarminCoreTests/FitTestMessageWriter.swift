/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, fixture from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Foundation

/// Byte-level FIT file writer for messages the FITSwiftSDK profile does not
/// type: emits a definition + data record pair per message with explicit
/// global/field numbers, then the header and file checksums the SDK
/// validates. Typed messages (whose global number the SDK profile knows)
/// still work: the file's field sizes must match the profile's base types.
enum FitTestMessageWriter {
    /// A FIT base type raw value.
    enum BaseType: UInt8 {
        case enumType = 0x00
        case sint8 = 0x01
        case uint8 = 0x02
        case sint16 = 0x83
        case uint16 = 0x84
        case sint32 = 0x85
        case uint32 = 0x86
        case float32 = 0x88
        case float64 = 0x89
        case byte = 0x0D
    }

    /// One field of a data record: its definition number, base type, and
    /// little-endian value bytes.
    struct Field {
        let number: UInt8
        let baseType: BaseType
        let valueBytes: [UInt8]
    }

    /// One message: its global number and its fields in file order.
    struct Message {
        let globalNumber: UInt16
        let fields: [Field]
    }

    static func field(_ number: UInt8, baseType: BaseType, valueBytes: [UInt8]) -> Field {
        Field(number: number, baseType: baseType, valueBytes: valueBytes)
    }

    static func uint8(_ number: UInt8, _ value: UInt8, baseType: BaseType = .uint8) -> Field {
        Field(number: number, baseType: baseType, valueBytes: [value])
    }

    static func uint16(_ number: UInt8, _ value: UInt16) -> Field {
        Field(number: number, baseType: .uint16, valueBytes: [UInt8(value & 0xFF), UInt8(value >> 8)])
    }

    static func uint32(_ number: UInt8, _ value: UInt32) -> Field {
        Field(
            number: number,
            baseType: .uint32,
            valueBytes: [
                UInt8(value & 0xFF),
                UInt8((value >> 8) & 0xFF),
                UInt8((value >> 16) & 0xFF),
                UInt8((value >> 24) & 0xFF),
            ]
        )
    }

    /// A byte-array field (base type BYTE); the field size is the byte count.
    static func bytes(_ number: UInt8, _ value: [UInt8]) -> Field {
        Field(number: number, baseType: .byte, valueBytes: value)
    }

    /// Builds a complete FIT file: 14-byte header, one definition + data
    /// record pair per message, and the file checksum.
    static func fitFile(messages: [Message]) -> [UInt8] {
        var data: [UInt8] = []
        for (index, message) in messages.enumerated() {
            // The local message type is a 4-bit field; each data record
            // immediately follows its own definition, so cycling the local
            // type is safe however many messages the file holds.
            let localType = UInt8(index % 16)
            // Definition record.
            data.append(0x40 | localType)
            data.append(0x00) // reserved
            data.append(0x00) // little-endian architecture
            data.append(UInt8(message.globalNumber & 0xFF))
            data.append(UInt8(message.globalNumber >> 8))
            data.append(UInt8(message.fields.count))
            for field in message.fields {
                data.append(field.number)
                data.append(UInt8(field.valueBytes.count))
                data.append(field.baseType.rawValue)
            }
            // Data record.
            data.append(localType)
            for field in message.fields {
                data.append(contentsOf: field.valueBytes)
            }
        }

        var header: [UInt8] = [
            14, // header size (with CRC)
            0x20, // protocol version 2.0
            0xD6, 0x08, // profile version 2230
        ]
        header.append(UInt8(data.count & 0xFF))
        header.append(UInt8((data.count >> 8) & 0xFF))
        header.append(UInt8((data.count >> 16) & 0xFF))
        header.append(UInt8((data.count >> 24) & 0xFF))
        header.append(contentsOf: [0x2E, 0x46, 0x49, 0x54]) // ".FIT"
        let headerCRC = crc16(header)
        header.append(UInt8(headerCRC & 0xFF))
        header.append(UInt8(headerCRC >> 8))

        var file = header + data
        let fileCRC = crc16(file)
        file.append(UInt8(fileCRC & 0xFF))
        file.append(UInt8(fileCRC >> 8))
        return file
    }

    /// The FIT file checksum: CRC-16 with the reflected polynomial 0xA001
    /// and a zero initial value (the checksum the fit-swift-sdk validates).
    static func crc16(_ bytes: [UInt8]) -> UInt16 {
        var crc: UInt16 = 0
        for byte in bytes {
            crc ^= UInt16(byte)
            for _ in 0..<8 {
                crc = crc & 1 == 0 ? crc >> 1 : (crc >> 1) ^ 0xA001
            }
        }
        return crc
    }

    /// IEEE 754 single precision to half-precision bits, for building
    /// `sleep_data_raw` rows.
    static func halfBits(_ value: Float) -> UInt16 {
        if value.isNaN { return 0x7E00 }
        if value == .infinity { return 0x7C00 }
        if value == -.infinity { return 0xFC00 }
        let bits = value.bitPattern
        let sign = UInt16((bits >> 16) & 0x8000)
        let exponentBits = Int((bits >> 23) & 0xFF)
        if exponentBits == 0 {
            // Zero or subnormal: no test value needs the half-precision
            // subnormal range, so they decode as a signed zero.
            return sign
        }
        let exponent = exponentBits - 127 + 15
        if exponent >= 31 { return sign | 0x7C00 }
        let mantissa = (bits & 0x007F_FFFF) >> 13
        return sign | UInt16(exponent << 10) | UInt16(mantissa)
    }

    /// The 20 payload bytes of a `sleep_data_raw` row from ten features.
    static func rawRowBytes(_ features: [Float]) -> [UInt8] {
        var bytes: [UInt8] = []
        for feature in features {
            let bits = halfBits(feature)
            bytes.append(UInt8(bits & 0xFF))
            bytes.append(UInt8(bits >> 8))
        }
        return bytes
    }
}
