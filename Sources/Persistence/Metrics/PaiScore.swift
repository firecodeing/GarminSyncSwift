import Foundation
import SQLiteData

@Table("pai_scores")
public struct PaiScore: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var date: Date
    public var value: Double
    public var deviceID: Device.ID?

    public init(date: Date, value: Double, deviceID: Device.ID? = nil) {
        id = UUID()
        self.date = date
        self.value = value
        self.deviceID = deviceID
    }
}
