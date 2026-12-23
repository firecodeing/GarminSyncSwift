import Foundation
import SQLiteData

@Table("resting_heart_rate_entries")
public struct RestingHeartRateEntry: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var date: Date
    public var restingHeartRate: Int?
    public var currentDayRestingHeartRate: Int?
    public var deviceID: Device.ID?

    public init(
        date: Date,
        restingHeartRate: Int? = nil,
        currentDayRestingHeartRate: Int? = nil,
        deviceID: Device.ID? = nil
    ) {
        id = UUID()
        self.date = date
        self.restingHeartRate = restingHeartRate
        self.currentDayRestingHeartRate = currentDayRestingHeartRate
        self.deviceID = deviceID
    }
}
