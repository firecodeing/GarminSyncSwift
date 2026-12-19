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

public struct SynchronizationMessage: GFDIMessage, Equatable, Sendable {
    public let garminMessage: GarminMessageId?
    public let synchronizationType: SynchronizationType
    public let syncBitmask: UInt64

    init(synchronizationType: SynchronizationType, syncBitmask: UInt64) {
        garminMessage = .synchronization
        self.synchronizationType = synchronizationType
        self.syncBitmask = syncBitmask
    }

    public var ackBytestream: [UInt8]? {
        GenericStatusMessage.acknowledgement(for: .synchronization).packet
    }

    public var shouldProceed: Bool {
        syncBitmask & Self.proceedBitmask != 0 || synchronizationType == .manual
    }

    static func parseIncoming(_ reader: inout MessageReader) throws -> SynchronizationMessage {
        let typeCode = try reader.readByte()
        guard let synchronizationType = SynchronizationType(rawValue: typeCode) else {
            throw GFDIParseError.unknownStatusCode(typeCode)
        }
        let size = try reader.readByte()
        let bitmask: UInt64
        switch size {
        case 8:
            bitmask = try reader.readLong()
        case 4:
            bitmask = UInt64(try reader.readInt())
        default:
            throw GFDIParseError.unknownStatusCode(size)
        }
        return SynchronizationMessage(synchronizationType: synchronizationType, syncBitmask: bitmask)
    }
}

extension SynchronizationMessage {
    private static let workoutsBit: UInt64 = 1 << 3
    private static let activitiesBit: UInt64 = 1 << 5
    private static let activitySummaryBit: UInt64 = 1 << 21
    private static let sleepBit: UInt64 = 1 << 26

    private static let proceedBitmask: UInt64 = workoutsBit | activitiesBit | activitySummaryBit | sleepBit
}
