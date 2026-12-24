public struct GarminSyncFile: Equatable, Hashable, Sendable {
    public let type: GarminSyncFileType

    public init(type: GarminSyncFileType) {
        self.type = type
    }
}
