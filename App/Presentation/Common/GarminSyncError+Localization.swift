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
        case .fileProcessingFailed(let fileType):
            return String(
                format: NSLocalizedString("Could not sync %@", comment: ""),
                fileType.localizedDisplayName
            )
        }
    }
}
