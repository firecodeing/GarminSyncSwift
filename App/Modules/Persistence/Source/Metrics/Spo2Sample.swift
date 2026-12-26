import Foundation
import SQLiteData

@Table("spo2_samples")
public struct Spo2Sample: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var timestamp: Date
    public var reading: Int?
    public var confidence: Int?
    public var mode: String?
    public var deviceID: Device.ID?

    public init(
        timestamp: Date,
        reading: Int? = nil,
        confidence: Int? = nil,
        mode: String? = nil,
        deviceID: Device.ID? = nil
    ) {
        id = UUID()
        self.timestamp = timestamp
        self.reading = reading
        self.confidence = confidence
        self.mode = mode
        self.deviceID = deviceID
    }
}
