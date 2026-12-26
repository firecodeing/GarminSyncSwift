import Foundation
import SQLiteData

@Table("hrv_summary_entries")
public struct HrvSummaryEntry: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var date: Date
    public var weeklyAverage: Double?
    public var lastNightAverage: Double?
    public var baselineLowUpper: Double?
    public var baselineBalancedLower: Double?
    public var baselineBalancedUpper: Double?
    public var deviceID: Device.ID?

    public init(
        date: Date,
        weeklyAverage: Double? = nil,
        lastNightAverage: Double? = nil,
        baselineLowUpper: Double? = nil,
        baselineBalancedLower: Double? = nil,
        baselineBalancedUpper: Double? = nil,
        deviceID: Device.ID? = nil
    ) {
        id = UUID()
        self.date = date
        self.weeklyAverage = weeklyAverage
        self.lastNightAverage = lastNightAverage
        self.baselineLowUpper = baselineLowUpper
        self.baselineBalancedLower = baselineBalancedLower
        self.baselineBalancedUpper = baselineBalancedUpper
        self.deviceID = deviceID
    }
}
