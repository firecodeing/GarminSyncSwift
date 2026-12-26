import Foundation
import SQLiteData

/// One dive-readiness record (Q8). Mirrors GarminEntities
/// `FitDiveReadinessSample`.
@Table("dive_readiness_samples")
public struct DiveReadinessSample: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var timestamp: Date
    public var diveReadiness: Int?
    public var deviceID: Device.ID?

    public init(timestamp: Date, diveReadiness: Int? = nil, deviceID: Device.ID? = nil) {
        id = UUID()
        self.timestamp = timestamp
        self.diveReadiness = diveReadiness
        self.deviceID = deviceID
    }
}
