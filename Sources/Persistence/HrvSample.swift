#if canImport(SwiftData)
import Foundation
import SwiftData

@Model
public final class HrvSample {
    public var timestamp: Date
    public var value: Double?
    @Relationship
    public var device: Device?

    public init(timestamp: Date, value: Double? = nil, device: Device? = nil) {
        self.timestamp = timestamp
        self.value = value
        self.device = device
    }
}
#endif
