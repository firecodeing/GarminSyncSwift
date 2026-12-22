#if canImport(SwiftData)
import Foundation
import SwiftData

@available(iOS 17, macOS 14, *)
@Model
public final class SleepStageEvent {
    public var startDate: Date
    public var endDate: Date
    /// Raw sleep stage value: "awake", "light", "rem" or "deep".
    public var stage: String
    @Relationship
    public var device: Device?

    public init(startDate: Date, endDate: Date, stage: String, device: Device? = nil) {
        self.startDate = startDate
        self.endDate = endDate
        self.stage = stage
        self.device = device
    }
}
#endif
