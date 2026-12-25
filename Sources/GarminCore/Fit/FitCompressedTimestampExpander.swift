import Foundation

/// Expands FIT files whose data messages use compressed-timestamp record
/// headers — the space-saving record form Garmin watches emit in
/// monitoring-type files. Garmin's fit-swift-sdk cannot decode them: its
/// decoder aborts the whole file on the first compressed header
/// (`DecoderError.unexpectedCompressedTimestampHeaderFound`), so the sync
/// marks the file failed and re-downloads it forever, and no record of the
/// file ever reaches the store.
///
/// The expander rewrites such a file into the equivalent file made only of
/// normal records, which the stock SDK decodes. Per the FIT protocol a
/// compressed record's header byte packs the local message type (bits 5-4)
/// and a 5-bit time offset (bits 4-0), and the record body omits the 4
/// timestamp bytes; the timestamp is the running reference timestamp with
/// its low 5 bits replaced by the offset, plus 0x20 when that would move
/// time backwards (the 32-second rollover — the same arithmetic
/// Gadgetbridge's `FitFile` importer performs). Every compressed record
/// becomes a normal data record against a re-emitted local definition that
/// carries an explicit `timestamp` field (253, uint32) filled with the
/// computed value; record bodies pass through untouched. The file header's
/// data size, the header checksum, and the file checksum are recomputed.
///
/// Files without compressed records are returned unchanged, as is any file
/// the walker cannot parse structurally — the SDK then rejects it exactly
/// as before.
public enum FitCompressedTimestampExpander {

    private enum Constants {
        static let compressedHeaderMask: UInt8 = 0x80
        static let definitionHeaderMask: UInt8 = 0x40
        static let developerDataMask: UInt8 = 0x20
        static let localMessageTypeMask: UInt8 = 0x0F
        static let compressedLocalMessageTypeMask: UInt8 = 0x03
        static let timeOffsetMask: UInt8 = 0x1F
        static let timestampFieldNumber: UInt8 = 253
        static let uint32BaseType: UInt8 = 0x86
        static let invalidUInt32: UInt32 = 0xFFFF_FFFF
        static let timestampRollover: UInt32 = 0x20
    }

    /// The expanded equivalent of `data`: every compressed-timestamp record
    /// rewritten into a normal record with an explicit timestamp field.
    /// Returns `data` itself when the file contains no compressed record,
    /// or when its structure cannot be walked.
    public static func expand(_ data: [UInt8]) -> [UInt8] {
        let headerSize = data.first.map(Int.init) ?? 0
        guard headerSize == 12 || headerSize == 14, data.count >= headerSize + 2 else { return data }
        guard
            data[8] == UInt8(ascii: "."), data[9] == UInt8(ascii: "F"),
            data[10] == UInt8(ascii: "I"), data[11] == UInt8(ascii: "T") else { return data }
        let dataSize = Int(readUInt32(data, at: 4))
        let recordsEnd = headerSize + dataSize
        guard dataSize >= 0, recordsEnd + 2 <= data.count else { return data }

        var definitions: [UInt8: MessageDefinition] = [:]
        var referenceTimestamp: UInt32?
        var variantsByBaseType: [UInt8: Variant] = [:]
        var variantSlotOwners: [UInt8: UInt8] = [:]
        var output = [UInt8]()
        var sawCompressedRecord = false

        var position = headerSize
        while position < recordsEnd {
            let recordHeader = data[position]

            if recordHeader & Constants.compressedHeaderMask != 0 {
                let localType = (recordHeader >> 5) & Constants.compressedLocalMessageTypeMask
                let timeOffset = recordHeader & Constants.timeOffsetMask
                guard
                    let definition = definitions[localType],
                    position + 1 + definition.dataLength <= recordsEnd else { return data }
                sawCompressedRecord = true

                // The FIT timestamp: the header's 5-bit offset resolved
                // against the running reference, with the 32-second
                // rollover when the offset would move time backwards.
                if let reference = referenceTimestamp {
                    let base = reference & ~UInt32(Constants.timeOffsetMask)
                    let low = reference & UInt32(Constants.timeOffsetMask)
                    let resolved = timeOffset >= low
                        ? base &+ UInt32(timeOffset)
                        : base &+ UInt32(timeOffset) &+ Constants.timestampRollover
                    referenceTimestamp = resolved
                }

                let bodyStart = position + 1
                let bodyEnd = bodyStart + definition.dataLength
                let body = Array(data[bodyStart..<bodyEnd])

                if definition.containsField(Constants.timestampFieldNumber) {
                    // The definition already declares a timestamp field, so
                    // the body carries its bytes: a plain data record is
                    // equivalent, and the body's own value wins for the
                    // running reference like any normal record.
                    output.append(localType)
                    output.append(contentsOf: body)
                    if
                        let offset = definition.offsetOfField(Constants.timestampFieldNumber),
                        let size = definition.sizeOfField(Constants.timestampFieldNumber), size >= 4,
                        offset + 4 <= body.count
                    {
                        let value = readUInt32(body, at: offset)
                        if value != Constants.invalidUInt32 {
                            referenceTimestamp = value
                        }
                    }
                } else if let variant = variant(
                    forBaseType: localType,
                    variantsByBaseType: &variantsByBaseType,
                    variantSlotOwners: &variantSlotOwners,
                    definitions: definitions
                ) {
                    // Re-emit the timestamp-carrying definition whenever the
                    // base definition changed or the slot was redefined since
                    // the last emission, then write the record with the
                    // computed timestamp ahead of the original body.
                    let variantDefinition = definition.prependingTimestampField()
                    if variant.emittedDefinition != variantDefinition {
                        output.append(contentsOf: variantDefinition.encoded(asLocalType: variant.slot))
                        variant.emittedDefinition = variantDefinition
                    }
                    output.append(variant.slot)
                    appendUInt32(&output, referenceTimestamp ?? Constants.invalidUInt32)
                    output.append(contentsOf: body)
                } else {
                    // Every local message type is in use, so the timestamp
                    // cannot be injected without a free slot. Keep the
                    // record — the parsers resolve it against their own
                    // running reference — rather than losing the file.
                    output.append(localType)
                    output.append(contentsOf: body)
                }
                position = bodyEnd
            } else if recordHeader & Constants.definitionHeaderMask != 0 {
                guard
                    let definition = MessageDefinition.parse(
                        data: data, at: position, recordsEnd: recordsEnd
                    )
                else { return data }
                definitions[definition.localType] = definition
                // A redefinition of a slot currently serving as a variant
                // target invalidates the emitted variant definition: it is
                // re-emitted before the next record that needs it.
                if let baseType = variantSlotOwners[definition.localType] {
                    variantsByBaseType[baseType]?.emittedDefinition = nil
                }
                output.append(contentsOf: data[position..<definition.end])
                position = definition.end
            } else {
                let localType = recordHeader & Constants.localMessageTypeMask
                guard
                    let definition = definitions[localType],
                    position + 1 + definition.dataLength <= recordsEnd else { return data }
                let bodyStart = position + 1
                // Any explicit timestamp field of a normal record becomes
                // the file's new running reference.
                if
                    let offset = definition.offsetOfField(Constants.timestampFieldNumber),
                    let size = definition.sizeOfField(Constants.timestampFieldNumber), size >= 4
                {
                    let value = readUInt32(data, at: bodyStart + offset)
                    if value != Constants.invalidUInt32 {
                        referenceTimestamp = value
                    }
                }
                output.append(contentsOf: data[position..<bodyStart + definition.dataLength])
                position = bodyStart + definition.dataLength
            }
        }

        guard sawCompressedRecord else { return data }

        var result = [UInt8](data[0..<headerSize])
        writeUInt32(&result, at: 4, value: UInt32(output.count))
        if headerSize == 14 {
            let headerCRC = crc16(Array(result[0..<12]))
            writeUInt16(&result, at: 12, value: headerCRC)
        }
        result.append(contentsOf: output)
        let fileCRC = crc16(result)
        appendUInt16(&result, fileCRC)
        if recordsEnd + 2 < data.count {
            // Chained bytes after the first file (a second FIT file in the
            // same download) pass through untouched.
            result.append(contentsOf: data[(recordsEnd + 2)...])
        }
        return result
    }

    // MARK: - Variant definitions

    /// The variant serving `baseType`, allocated on first use: a local
    /// message type that no definition of the file occupies, from 4 up so
    /// it can never collide with the compressed header's 2-bit type space.
    /// Nil when all sixteen types are in use.
    private static func variant(
        forBaseType baseType: UInt8,
        variantsByBaseType: inout [UInt8: Variant],
        variantSlotOwners: inout [UInt8: UInt8],
        definitions: [UInt8: MessageDefinition]
    ) -> Variant? {
        // Reuse the allocated slot unless the file redefined it since; a
        // redefinition invalidates the slot and a fresh one is allocated.
        if let existing = variantsByBaseType[baseType], definitions[existing.slot] == nil {
            return existing
        }
        guard
            let slot = (UInt8(4)...15).first(where: {
                definitions[$0] == nil && variantSlotOwners[$0] == nil
            })
        else { return nil }
        let variant = Variant(slot: slot)
        variantsByBaseType[baseType] = variant
        variantSlotOwners[slot] = baseType
        return variant
    }

    /// One allocated variant local message type for a base local type,
    /// plus the definition bytes last emitted for it.
    private final class Variant {
        let slot: UInt8
        var emittedDefinition: MessageDefinition?

        init(slot: UInt8) {
            self.slot = slot
        }
    }

    // MARK: - Record structure

    /// A field of a message definition: number, byte size, and FIT base type.
    private struct FieldDefinition: Equatable {
        let number: UInt8
        let size: UInt8
        let baseType: UInt8
    }

    /// A definition record, parsed to the extent the expander needs: the
    /// local type it defines, its global message number, and its fields
    /// (developer fields included) so record bodies can be walked and a
    /// timestamp-carrying variant can be re-emitted.
    private struct MessageDefinition: Equatable {
        let localType: UInt8
        let globalMessageNumber: UInt16
        let fields: [FieldDefinition]
        let developerFields: [FieldDefinition]

        /// The length of a data record body under this definition.
        var dataLength: Int {
            fields.reduce(0) { $0 + Int($1.size) } + developerFields.reduce(0) { $0 + Int($1.size) }
        }

        func containsField(_ number: UInt8) -> Bool {
            fields.contains { $0.number == number }
        }

        /// The byte offset of a field's value inside a record body.
        func offsetOfField(_ number: UInt8) -> Int? {
            var offset = 0
            for field in fields {
                if field.number == number { return offset }
                offset += Int(field.size)
            }
            return nil
        }

        func sizeOfField(_ number: UInt8) -> Int? {
            fields.first { $0.number == number }.map { Int($0.size) }
        }

        /// The same definition with an explicit `timestamp` field (253,
        /// uint32, little-endian) in front, as a writer of normal records
        /// would have declared it.
        func prependingTimestampField() -> MessageDefinition {
            guard !containsField(Constants.timestampFieldNumber) else { return self }
            return MessageDefinition(
                localType: localType,
                globalMessageNumber: globalMessageNumber,
                fields: [
                    FieldDefinition(
                        number: Constants.timestampFieldNumber,
                        size: 4,
                        baseType: Constants.uint32BaseType
                    ),
                ] + fields,
                developerFields: developerFields
            )
        }

        /// The definition record bytes for this definition under `localType`.
        func encoded(asLocalType localType: UInt8) -> [UInt8] {
            var bytes: [UInt8] = [Constants.definitionHeaderMask | localType, 0, 0]
            appendUInt16(&bytes, globalMessageNumber)
            bytes.append(UInt8(fields.count))
            for field in fields {
                bytes.append(field.number)
                bytes.append(field.size)
                bytes.append(field.baseType)
            }
            if !developerFields.isEmpty {
                bytes.append(UInt8(developerFields.count))
                for field in developerFields {
                    bytes.append(field.number)
                    bytes.append(field.size)
                    bytes.append(field.baseType)
                }
            }
            return bytes
        }

        init(
            localType: UInt8,
            globalMessageNumber: UInt16,
            fields: [FieldDefinition],
            developerFields: [FieldDefinition],
            recordEnd: Int = 0
        ) {
            self.localType = localType
            self.globalMessageNumber = globalMessageNumber
            self.fields = fields
            self.developerFields = developerFields
            self.recordEnd = recordEnd
        }

        /// Parses the definition record at `at`. Nil when the record is
        /// truncated or declares a big-endian architecture, which the
        /// expander does not rewrite.
        static func parse(data: [UInt8], at: Int, recordsEnd: Int) -> MessageDefinition? {
            guard at + 6 <= recordsEnd else { return nil }
            let recordHeader = data[at]
            let localType = recordHeader & Constants.localMessageTypeMask
            // FIT files from Garmin watches are little-endian; the expander
            // leaves big-endian files to the SDK unchanged.
            guard data[at + 2] == 0 else { return nil }
            let globalMessageNumber = UInt16(data[at + 3]) | UInt16(data[at + 4]) << 8
            let fieldCount = Int(data[at + 5])
            let fieldsStart = at + 6
            guard fieldsStart + 3 * fieldCount <= recordsEnd else { return nil }
            var parsedFields: [FieldDefinition] = []
            for index in 0..<fieldCount {
                let start = fieldsStart + 3 * index
                parsedFields.append(
                    FieldDefinition(number: data[start], size: data[start + 1], baseType: data[start + 2])
                )
            }
            var end = fieldsStart + 3 * fieldCount
            var parsedDeveloperFields: [FieldDefinition] = []
            if recordHeader & Constants.developerDataMask != 0 {
                guard end + 1 <= recordsEnd else { return nil }
                let developerFieldCount = Int(data[end])
                end += 1
                guard end + 3 * developerFieldCount <= recordsEnd else { return nil }
                for index in 0..<developerFieldCount {
                    let start = end + 3 * index
                    parsedDeveloperFields.append(
                        FieldDefinition(
                            number: data[start], size: data[start + 1], baseType: data[start + 2]
                        )
                    )
                }
                end += 3 * developerFieldCount
            }
            return MessageDefinition(
                localType: localType,
                globalMessageNumber: globalMessageNumber,
                fields: parsedFields,
                developerFields: parsedDeveloperFields,
                recordEnd: end
            )
        }

        /// The byte offset just past the definition record.
        var end: Int { recordEnd }

        private let recordEnd: Int
    }

    // MARK: - Checksums and little-endian integers

    /// The FIT file checksum: CRC-16 with the reflected polynomial 0xA001
    /// (CRC-16/ARC) and a zero initial value — the checksum the fit-swift-sdk
    /// validates against, so rewritten files must carry it too.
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

    private static func readUInt32(_ data: [UInt8], at offset: Int) -> UInt32 {
        guard offset + 4 <= data.count else { return Constants.invalidUInt32 }
        return UInt32(data[offset])
            | UInt32(data[offset + 1]) << 8
            | UInt32(data[offset + 2]) << 16
            | UInt32(data[offset + 3]) << 24
    }

    private static func writeUInt32(_ data: inout [UInt8], at offset: Int, value: UInt32) {
        data[offset] = UInt8(value & 0xFF)
        data[offset + 1] = UInt8((value >> 8) & 0xFF)
        data[offset + 2] = UInt8((value >> 16) & 0xFF)
        data[offset + 3] = UInt8((value >> 24) & 0xFF)
    }

    private static func appendUInt32(_ data: inout [UInt8], _ value: UInt32) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
        data.append(UInt8((value >> 16) & 0xFF))
        data.append(UInt8((value >> 24) & 0xFF))
    }

    private static func appendUInt16(_ data: inout [UInt8], _ value: UInt16) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
    }

    private static func writeUInt16(_ data: inout [UInt8], at offset: Int, value: UInt16) {
        data[offset] = UInt8(value & 0xFF)
        data[offset + 1] = UInt8((value >> 8) & 0xFF)
    }
}
