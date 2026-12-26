import Foundation
import SQLiteData

/// The device registration state (Q7): a single-row table keyed by a fixed
/// sentinel id, replacing the previous UserDefaults storage. The store
/// always uses one fixed sentinel id for the single row.
@Table("device_registration")
public struct DeviceRegistration: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var hasRegisteredDevice: Bool
    public var lastConnectedDeviceId: String?

    public init(id: UUID = UUID(), hasRegisteredDevice: Bool = false, lastConnectedDeviceId: String? = nil) {
        self.id = id
        self.hasRegisteredDevice = hasRegisteredDevice
        self.lastConnectedDeviceId = lastConnectedDeviceId
    }
}
