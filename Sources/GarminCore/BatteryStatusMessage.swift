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

/// Port of Gadgetbridge's `BatteryStatusMessage`: the watch battery status
/// (wire status flags, voltage and remaining percent). Gadgetbridge only logs
/// the message as not-yet supported; this port exposes the parsed values so
/// they can be persisted and shown in the app.
public struct BatteryStatusMessage: GFDIMessage, Equatable, Sendable {
    public let garminMessage: GarminMessageId?
    public let wireStatus: UInt8
    /// Battery voltage in volts (wire byte divided by 100).
    public let voltage: Double
    /// Remaining battery percent.
    public let percent: Int

    init(garminMessage: GarminMessageId?, wireStatus: UInt8, voltage: Double, percent: Int) {
        self.garminMessage = garminMessage
        self.wireStatus = wireStatus
        self.voltage = voltage
        self.percent = percent
    }

    /// Human-readable status decoded from the `wireStatus & 0x70` flags,
    /// port of the mapping in Gadgetbridge's `BatteryStatusMessage`.
    public var statusDescription: String {
        switch wireStatus & 0x70 {
        case 0x10: return "good"
        case 0x20: return "ok"
        case 0x30: return "low"
        case 0x40: return "critical"
        case 0x50: return "new"
        case 0x70: return "invalid"
        default: return String(wireStatus & 0x70, radix: 2)
        }
    }

    public var ackBytestream: [UInt8]? {
        GenericStatusMessage.acknowledgement(for: .batteryStatus).packet
    }

    static func parseIncoming(_ reader: inout MessageReader) throws -> BatteryStatusMessage {
        let wireStatus = try reader.readByte()
        let voltage = Double(try reader.readByte()) / 100.0
        let percent = Int(try reader.readByte())
        // bytes 3-6 have unknown meaning and are ignored
        return BatteryStatusMessage(
            garminMessage: .batteryStatus,
            wireStatus: wireStatus,
            voltage: voltage,
            percent: percent
        )
    }
}
