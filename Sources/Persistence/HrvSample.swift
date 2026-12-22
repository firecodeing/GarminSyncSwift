#if canImport(SwiftData)
import Foundation
import SwiftData

@available(iOS 17, macOS 14, *)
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
