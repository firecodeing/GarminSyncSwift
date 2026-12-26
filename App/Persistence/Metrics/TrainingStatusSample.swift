import Foundation
import SQLiteData

/// One `load_history` record: the training status (Q8). Mirrors GarminEntities
/// `FitTrainingStatusSample`; `paused` is synthesized by the parser.
@Table("training_status_samples")
public struct TrainingStatusSample: Equatable, Identifiable, Sendable {
    /// The training status, mirroring `FitTrainingStatus`.
    public enum Status: Int, Sendable {
        case paused = -1
        case noStatus = 0
        case detraining = 1
        case unproductive = 2
        case overreaching = 3
        case maintaining = 4
        case recovery = 5
        case peaking = 6
        case productive = 7
        case strained = 8
    }

    public let id: UUID
    public var timestamp: Date
    /// Nil when the raw status value is unknown.
    public var status: Status?
    public var deviceID: Device.ID?

    public init(timestamp: Date, status: Status? = nil, deviceID: Device.ID? = nil) {
        id = UUID()
        self.timestamp = timestamp
        self.status = status
        self.deviceID = deviceID
    }
}

extension TrainingStatusSample.Status: QueryBindable {}
