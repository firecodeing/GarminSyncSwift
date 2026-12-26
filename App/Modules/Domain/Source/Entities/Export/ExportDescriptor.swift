import Foundation

/// Describes a file to export: its type, optional date, optional suffix,
/// and file extension. Bundles the related naming parameters so callers
/// don't pass them separately.
public struct ExportDescriptor: Sendable {
    public let typeName: String
    public let date: Date?
    public let suffix: String
    public let fileExtension: String

    public init(typeName: String, date: Date? = nil, suffix: String = "", fileExtension: String) {
        self.typeName = typeName
        self.date = date
        self.suffix = suffix
        self.fileExtension = fileExtension
    }
}
