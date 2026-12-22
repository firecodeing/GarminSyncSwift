#if canImport(SwiftData)
import Foundation
import SwiftData

@available(iOS 17, macOS 14, *)
@Model
public final class RestingHeartRateEntry {
    public var date: Date
    public var restingHeartRate: Int?
    public var currentDayRestingHeartRate: Int?
    @Relationship
    public var device: Device?

    public init(
        date: Date,
        restingHeartRate: Int? = nil,
        currentDayRestingHeartRate: Int? = nil,
        device: Device? = nil
    ) {
        self.date = date
        self.restingHeartRate = restingHeartRate
        self.currentDayRestingHeartRate = currentDayRestingHeartRate
        self.device = device
    }
}
#endif
