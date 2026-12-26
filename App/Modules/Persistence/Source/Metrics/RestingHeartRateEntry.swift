import Foundation
import SQLiteData

/// One resting heart-rate entry. Both properties stay individually optional;
/// "at least one filled" (DM4) is enforced twice: the persist loop skips
/// samples where both FIT values are nil, and the table carries a SQL CHECK
/// constraint (`restingHeartRate IS NOT NULL OR currentDayRestingHeartRate IS
/// NOT NULL`) as a backstop.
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
