import Domain
import Foundation

extension FitImportError {
    /// The user-facing text of one import error, shared by the failure
    /// alert and the import list's failed rows.
    var localizedMessage: String {
        switch self {
        case .notValidFitFile:
            return String(localized: "The selected file is not a valid FIT file.")
        case .fileTooLarge:
            return String(localized: "The selected file is larger than the 100 MB import limit.")
        case .unsupportedType:
            return String(
                // swiftlint:disable:next line_length long localized string
                localized: "This file type isn't supported for import. Supported kinds: activity, monitoring, sleep, heart rate variability, weight and blood pressure."
            )
        case .parseFailed:
            return String(localized: "The FIT file could not be parsed.")
        case .securityScopedAccessFailed:
            return String(localized: "The selected file could not be accessed.")
        case .saveFailed:
            return String(localized: "The imported data could not be saved.")
        case .filePickerFailed:
            return String(localized: "The file could not be selected.")
        }
    }
}
