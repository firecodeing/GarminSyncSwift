import Domain
import SwiftUI

/// Maps a connection state to the status label and badge color of the
/// device settings screen.
enum ConnectionStateMapper {
    static func statusLabel(for state: GarminConnectionState) -> String {
        switch state {
        case .connected:
            return String(localized: "Connected")
        case .reconnecting:
            return String(localized: "Reconnecting…")
        case .connecting:
            return String(localized: "Connecting…")
        case .pairing:
            return String(localized: "Pairing…")
        case .disconnected:
            return String(localized: "Disconnected")
        }
    }

    static func badgeColor(for state: GarminConnectionState) -> Color {
        switch state {
        case .connected:
            return .green
        case .connecting, .pairing, .reconnecting:
            return .orange
        case .disconnected:
            return .gray
        }
    }
}
