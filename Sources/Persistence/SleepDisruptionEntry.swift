#if canImport(SwiftData)
import Foundation
import SwiftData

@available(iOS 17, macOS 14, *)
@Model
public final class SleepDisruptionEntry {
    public var date: Date
    public var severity: Int?
    public var overnight: Bool
    @Relationship
    public var device: Device?

    public init(date: Date, severity: Int? = nil, overnight: Bool = false, device: Device? = nil) {
        self.date = date
        self.severity = severity
        self.overnight = overnight
        self.device = device
    }
}
#endif
