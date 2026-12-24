import Foundation
import SQLiteData

@Table("sleep_disruption_entries")
public struct SleepDisruptionEntry: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var date: Date
    public var severity: Int?
    public var overnight: Bool
    public var deviceID: Device.ID?

    public init(date: Date, severity: Int? = nil, overnight: Bool = false, deviceID: Device.ID? = nil) {
        id = UUID()
        self.date = date
        self.severity = severity
        self.overnight = overnight
        self.deviceID = deviceID
    }
}
