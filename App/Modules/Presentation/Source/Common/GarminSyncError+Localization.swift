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
        case .pairingRegistrationRejected:
            return String(
                localized: "The watch rejected the connection setup. Try pairing again."
            )
        case .pairingConfirmationFailed:
            return String(
                // swiftlint:disable:next line_length long localized string
                localized: "The pair request was not confirmed on your iPhone or the watch. Try selecting the watch again."
            )
        }
    }
}
