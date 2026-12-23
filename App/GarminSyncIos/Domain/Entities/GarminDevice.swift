import Foundation

struct GarminDevice: Equatable, Hashable, Sendable {
    let id: UUID
    let name: String?
    let rssi: Int

    init(id: UUID, name: String? = nil, rssi: Int = 0) {
        self.id = id
        self.name = name
        self.rssi = rssi
    }
}
