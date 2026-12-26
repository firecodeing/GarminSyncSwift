import Foundation
import SQLiteData

/// One `hill_score` record: the hill score of the last activity with its
/// strength and endurance (Q8). Mirrors GarminEntities `FitHillScoreSample`.
@Table("hill_score_samples")
public struct HillScoreSample: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var timestamp: Date
    public var hillEndurance: Int?
    public var hillScore: Int?
    public var hillStrength: Int?
    /// The record's level, stored raw (no defined value set).
    public var level: Int?
    public var deviceID: Device.ID?

    public init(
        timestamp: Date,
        hillEndurance: Int? = nil,
        hillScore: Int? = nil,
        hillStrength: Int? = nil,
        level: Int? = nil,
        deviceID: Device.ID? = nil
    ) {
        id = UUID()
        self.timestamp = timestamp
        self.hillEndurance = hillEndurance
        self.hillScore = hillScore
        self.hillStrength = hillStrength
        self.level = level
        self.deviceID = deviceID
    }
}
