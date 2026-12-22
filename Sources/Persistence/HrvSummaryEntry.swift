#if canImport(SwiftData)
import Foundation
import SwiftData

@available(iOS 17, macOS 14, *)
@Model
public final class HrvSummaryEntry {
    public var date: Date
    public var weeklyAverage: Double?
    public var lastNightAverage: Double?
    public var baselineLowUpper: Double?
    public var baselineBalancedLower: Double?
    public var baselineBalancedUpper: Double?
    @Relationship
    public var device: Device?

    public init(
        date: Date,
        weeklyAverage: Double? = nil,
        lastNightAverage: Double? = nil,
        baselineLowUpper: Double? = nil,
        baselineBalancedLower: Double? = nil,
        baselineBalancedUpper: Double? = nil,
        device: Device? = nil
    ) {
        self.date = date
        self.weeklyAverage = weeklyAverage
        self.lastNightAverage = lastNightAverage
        self.baselineLowUpper = baselineLowUpper
        self.baselineBalancedLower = baselineBalancedLower
        self.baselineBalancedUpper = baselineBalancedUpper
        self.device = device
    }
}
#endif
