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
        case .fileProcessingFailed(let fileName):
            return String(
                format: NSLocalizedString("Could not sync %@", comment: ""),
                fileName
            )
        case .filesFailedToSync(let failedFileNames):
            return String(
                format: NSLocalizedString("Could not sync %d file(s): %@", comment: ""),
                failedFileNames.count,
                failedFileNames.joined(separator: ", ")
            )
        }
    }
}
