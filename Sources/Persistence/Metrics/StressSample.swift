#if canImport(SwiftData)
import Foundation
import SwiftData

@Model
public final class StressSample {
    public var timestamp: Date
    public var value: Int?
    @Relationship
    public var device: Device?

    public init(timestamp: Date, value: Int? = nil, device: Device? = nil) {
        self.timestamp = timestamp
        self.value = value
        self.device = device
    }
}
#endif
