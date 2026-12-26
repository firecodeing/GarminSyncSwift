import Foundation
import SQLiteData

@Table("devices")
public struct Device: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var deviceId: String
    public var name: String
    public var productName: String?
    public var firmwareVersion: String?
    public var lastSyncDate: Date?
    public var batteryLevel: Int?

    public init(
        deviceId: String,
        name: String,
        productName: String? = nil,
        firmwareVersion: String? = nil,
        lastSyncDate: Date? = nil,
        batteryLevel: Int? = nil
    ) {
        id = UUID()
        self.deviceId = deviceId
        self.name = name
        self.productName = productName
        self.firmwareVersion = firmwareVersion
        self.lastSyncDate = lastSyncDate
        self.batteryLevel = batteryLevel
    }
}
