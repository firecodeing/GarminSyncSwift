#if canImport(SwiftData)
import Foundation
import SwiftData

@available(iOS 17, macOS 14, *)
@Model
public final class Spo2Sample {
    public var timestamp: Date
    public var reading: Int?
    public var confidence: Int?
    public var mode: String?
    @Relationship
    public var device: Device?

    public init(
        timestamp: Date,
        reading: Int? = nil,
        confidence: Int? = nil,
        mode: String? = nil,
        device: Device? = nil
    ) {
        self.timestamp = timestamp
        self.reading = reading
        self.confidence = confidence
        self.mode = mode
        self.device = device
    }
}
#endif
