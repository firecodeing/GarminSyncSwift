#if canImport(SwiftData)
import Foundation
import SwiftData

@available(iOS 17, macOS 14, *)
@Model
public final class BodyBatterySample {
    public var timestamp: Date
    public var level: Int?
    @Relationship
    public var device: Device?

    public init(timestamp: Date, level: Int? = nil, device: Device? = nil) {
        self.timestamp = timestamp
        self.level = level
        self.device = device
    }
}
#endif
