import Foundation
import SQLiteData

/// One endurance-score record (Q8). Mirrors GarminEntities
/// `FitEnduranceScoreSample`.
@Table("endurance_score_samples")
public struct EnduranceScoreSample: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var timestamp: Date
    public var enduranceScore: Int?
    /// The record's level, stored raw (no defined value set).
    public var level: Int?
    public var deviceID: Device.ID?

    public init(timestamp: Date, enduranceScore: Int? = nil, level: Int? = nil, deviceID: Device.ID? = nil) {
        id = UUID()
        self.timestamp = timestamp
        self.enduranceScore = enduranceScore
        self.level = level
        self.deviceID = deviceID
    }
}
