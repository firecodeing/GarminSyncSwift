struct GarminSyncFile: Equatable, Hashable, Sendable {
    let name: String

    init(name: String) {
        self.name = name
    }
}
