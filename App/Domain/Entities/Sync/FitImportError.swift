import Foundation

/// User-facing FIT import failure reasons (pure Domain error enum, no
/// localized strings — Presentation maps each case to its localized
/// text). Mirrors the cases of the Data conformance's import failures.
public enum FitImportError: Error, Equatable, Sendable {
    /// The picked bytes are not a readable FIT file.
    case notValidFitFile
    /// The picked file exceeds the size limit.
    case fileTooLarge
    /// The resolved file type has no typed parser.
    case unsupportedType
    /// The typed parser threw.
    case parseFailed
    /// The security-scoped resource of the picked file could not be read.
    case securityScopedAccessFailed
    /// The local store save failed.
    case saveFailed
    /// The document picker delivered an error instead of a URL.
    case filePickerFailed
}
