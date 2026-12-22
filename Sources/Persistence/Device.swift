#if canImport(SwiftData)
import Foundation
import SwiftData

@available(iOS 17, macOS 14, *)
@Model
public final class Device {
    @Attribute(.unique)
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
        self.deviceId = deviceId
        self.name = name
        self.productName = productName
        self.firmwareVersion = firmwareVersion
        self.lastSyncDate = lastSyncDate
        self.batteryLevel = batteryLevel
    }
}
#endif
