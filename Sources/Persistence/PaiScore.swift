#if canImport(SwiftData)
import Foundation
import SwiftData

@available(iOS 17, macOS 14, *)
@Model
public final class PaiScore {
    @Attribute(.unique)
    public var date: Date
    public var value: Double
    @Relationship
    public var device: Device?

    public init(date: Date, value: Double, device: Device? = nil) {
        self.date = date
        self.value = value
        self.device = device
    }
}
#endif
