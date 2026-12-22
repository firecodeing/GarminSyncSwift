#if canImport(SwiftData)
import Foundation
import SwiftData

@available(iOS 17, macOS 14, *)
@Model
public final class RestingMetabolicRateEntry {
    public var date: Date
    public var restingMetabolicRate: Int?
    @Relationship
    public var device: Device?

    public init(date: Date, restingMetabolicRate: Int? = nil, device: Device? = nil) {
        self.date = date
        self.restingMetabolicRate = restingMetabolicRate
        self.device = device
    }
}
#endif
