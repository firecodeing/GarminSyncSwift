import Foundation

/// Describes a file to export: its type, optional date, optional suffix,
/// and file extension. Bundles the related naming parameters so callers
/// don't pass them separately.
struct ExportDescriptor: Sendable {
    let typeName: String
    let date: Date?
    let suffix: String
    let fileExtension: String

    init(typeName: String, date: Date? = nil, suffix: String = "", fileExtension: String) {
        self.typeName = typeName
        self.date = date
        self.suffix = suffix
        self.fileExtension = fileExtension
    }
}
