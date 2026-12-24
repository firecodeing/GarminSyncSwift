import Foundation
import SQLiteData

@Table("nap_entries")
public struct NapEntry: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var startDate: Date
    public var endDate: Date?
    public var deviceID: Device.ID?

    public init(startDate: Date, endDate: Date? = nil, deviceID: Device.ID? = nil) {
        id = UUID()
        self.startDate = startDate
        self.endDate = endDate
        self.deviceID = deviceID
    }
}
