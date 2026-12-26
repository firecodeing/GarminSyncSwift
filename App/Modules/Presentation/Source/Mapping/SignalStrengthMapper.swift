import Foundation

/// Maps a Bluetooth RSSI value to the status badge tint of a scanned
/// device: a strong signal reads as good, a fair signal as info, and a
/// weak signal as a warning.
enum SignalStrengthMapper {
    static func pillTint(for rssi: Int) -> StatusBadge.Tint {
        if rssi >= -60 { return .good }
        if rssi >= -75 { return .info }
        return .warn
    }
}
