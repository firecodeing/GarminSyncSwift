import Domain
import Foundation

extension GarminSyncError {
    var localizedMessage: String {
        switch self {
        case .connectionFailed(let deviceName):
            let name = deviceName ?? String(localized: "Unknown Device")
            return String(
                format: NSLocalizedString("Failed to connect to %@", comment: ""),
                name
            )
        case .encodingFailed:
            return String(localized: "Could not encode request")
        case .pairingTimedOut:
            return String(
                localized: "Pairing timed out. Confirm the pair request on your iPhone and the watch, then try again."
            )
        }
    }
}
