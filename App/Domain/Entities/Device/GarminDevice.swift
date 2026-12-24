import Foundation

public struct GarminDevice: Equatable, Hashable, Sendable {
    public let id: UUID
    public let name: String?
    public let rssi: Int

    public init(id: UUID, name: String? = nil, rssi: Int = 0) {
        self.id = id
        self.name = name
        self.rssi = rssi
    }
}
