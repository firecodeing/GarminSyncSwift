import Foundation
import SQLiteData

/// One training-readiness record (Q8). Mirrors GarminEntities
/// `FitTrainingReadinessSample`.
@Table("training_readiness_samples")
public struct TrainingReadinessSample: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var timestamp: Date
    public var trainingReadiness: Int?
    /// The record's level, stored raw (no defined value set).
    public var level: Int?
    public var deviceID: Device.ID?

    public init(timestamp: Date, trainingReadiness: Int? = nil, level: Int? = nil, deviceID: Device.ID? = nil) {
        id = UUID()
        self.timestamp = timestamp
        self.trainingReadiness = trainingReadiness
        self.level = level
        self.deviceID = deviceID
    }
}
