import Foundation
import SQLiteData

/// One recovery-time record: minutes of recovery; 0 is a real reading (Q8).
/// Mirrors GarminEntities `FitRecoveryTimeSample`.
@Table("recovery_time_samples")
public struct RecoveryTimeSample: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var timestamp: Date
    public var recoveryMinutes: Int?
    public var deviceID: Device.ID?

    public init(timestamp: Date, recoveryMinutes: Int? = nil, deviceID: Device.ID? = nil) {
        id = UUID()
        self.timestamp = timestamp
        self.recoveryMinutes = recoveryMinutes
        self.deviceID = deviceID
    }
}
