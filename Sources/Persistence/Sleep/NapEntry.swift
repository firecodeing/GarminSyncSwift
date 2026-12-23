#if canImport(SwiftData)
import Foundation
import SwiftData

@Model
public final class NapEntry {
    public var startDate: Date
    public var endDate: Date?
    @Relationship
    public var device: Device?

    public init(startDate: Date, endDate: Date? = nil, device: Device? = nil) {
        self.startDate = startDate
        self.endDate = endDate
        self.device = device
    }
}
#endif
