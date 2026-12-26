import Foundation
import SQLiteData

@Table("resting_metabolic_rate_entries")
public struct RestingMetabolicRateEntry: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var date: Date
    /// Required (DM3): the persist loop skips samples whose FIT value is
    /// missing.
    public var restingMetabolicRate: Int
    public var deviceID: Device.ID?

    public init(date: Date, restingMetabolicRate: Int, deviceID: Device.ID? = nil) {
        id = UUID()
        self.date = date
        self.restingMetabolicRate = restingMetabolicRate
        self.deviceID = deviceID
    }
}
