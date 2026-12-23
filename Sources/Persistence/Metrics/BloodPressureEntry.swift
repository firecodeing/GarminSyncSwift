import Foundation
import SQLiteData

@Table("blood_pressure_entries")
public struct BloodPressureEntry: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var date: Date
    public var systolic: Int?
    public var diastolic: Int?
    public var meanArterialPressure: Int?
    public var heartRate: Int?
    public var deviceID: Device.ID?

    public init(
        date: Date,
        systolic: Int? = nil,
        diastolic: Int? = nil,
        meanArterialPressure: Int? = nil,
        heartRate: Int? = nil,
        deviceID: Device.ID? = nil
    ) {
        id = UUID()
        self.date = date
        self.systolic = systolic
        self.diastolic = diastolic
        self.meanArterialPressure = meanArterialPressure
        self.heartRate = heartRate
        self.deviceID = deviceID
    }
}
