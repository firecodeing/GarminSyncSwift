import Foundation

/// Sendable DTO of a device row stored in SwiftData. Pickers and import
/// flows use it so that no `PersistentModel` object leaves the persistence
/// actor.
struct DeviceInfo: Equatable, Sendable {
    let deviceId: String
    let name: String

    init(deviceId: String, name: String) {
        self.deviceId = deviceId
        self.name = name
    }
}
