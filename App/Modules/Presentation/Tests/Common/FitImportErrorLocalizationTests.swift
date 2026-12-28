import Testing
@testable import Domain
@testable import Presentation

/// Locks the FIT import error localization extracted from the import
/// view model into the `FitImportError+Localization` extension: every
/// error case maps to its user-facing text, shared by the failure
/// alert and the import list's failed rows.
struct FitImportErrorLocalizationTests {
    @Test
    func everyCaseHasANonEmptyMessage() {
        let errors: [FitImportError] = [
            .notValidFitFile,
            .fileTooLarge,
            .unsupportedType,
            .parseFailed,
            .securityScopedAccessFailed,
            .saveFailed,
            .filePickerFailed,
        ]
        for error in errors {
            #expect(!error.localizedMessage.isEmpty)
        }
    }

    @Test
    func messagesMatchTheLocalizedStrings() {
        #expect(FitImportError.notValidFitFile
            .localizedMessage == String(localized: "The selected file is not a valid FIT file."))
        #expect(
            FitImportError.fileTooLarge.localizedMessage
                == String(localized: "The selected file is larger than the 100 MB import limit.")
        )
        #expect(FitImportError.parseFailed.localizedMessage == String(localized: "The FIT file could not be parsed."))
        #expect(
            FitImportError.securityScopedAccessFailed.localizedMessage
                == String(localized: "The selected file could not be accessed.")
        )
        #expect(FitImportError.saveFailed
            .localizedMessage == String(localized: "The imported data could not be saved."))
        #expect(FitImportError.filePickerFailed
            .localizedMessage == String(localized: "The file could not be selected."))
    }
}
