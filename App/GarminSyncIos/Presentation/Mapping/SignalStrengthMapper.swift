import SwiftUI

/// Maps a Bluetooth RSSI value to the badge tint of a scanned device.
enum SignalStrengthMapper {
    static func tint(for rssi: Int) -> Color {
        if rssi >= -60 { return .green }
        if rssi >= -75 { return .orange }
        return .red
    }
}
