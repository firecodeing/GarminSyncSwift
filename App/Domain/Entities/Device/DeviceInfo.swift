import Foundation

/// Sendable DTO of a device row stored in SwiftData. Pickers and import
/// flows use it so that no `PersistentModel` object leaves the persistence
/// actor.
public struct DeviceInfo: Equatable, Sendable {
    public let deviceId: String
    public let name: String

    public init(deviceId: String, name: String) {
        self.deviceId = deviceId
        self.name = name
    }
}
