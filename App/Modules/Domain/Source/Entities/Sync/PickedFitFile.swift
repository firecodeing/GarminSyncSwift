import Foundation

/// A picked FIT file loaded into memory, with its detected Domain file
/// type (nil when the file is a readable FIT file whose type needs manual
/// selection). Pure data: bytes plus the Domain ``GarminSyncFileType``
/// enum, so no GarminCore type crosses into Presentation.
public struct PickedFitFile: Equatable, Sendable {
    public let data: [UInt8]
    public let detectedType: GarminSyncFileType?

    public init(data: [UInt8], detectedType: GarminSyncFileType?) {
        self.data = data
        self.detectedType = detectedType
    }
}
