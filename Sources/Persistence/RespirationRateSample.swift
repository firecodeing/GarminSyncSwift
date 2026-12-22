#if canImport(SwiftData)
import Foundation
import SwiftData

@available(iOS 17, macOS 14, *)
@Model
public final class RespirationRateSample {
    public var timestamp: Date
    public var rate: Double?
    @Relationship
    public var device: Device?

    public init(timestamp: Date, rate: Double? = nil, device: Device? = nil) {
        self.timestamp = timestamp
        self.rate = rate
        self.device = device
    }
}
#endif
