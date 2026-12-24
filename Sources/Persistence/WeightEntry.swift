import Foundation
import SQLiteData

@Table("weight_entries")
public struct WeightEntry: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var date: Date
    public var weight: Double?
    public var percentFat: Double?
    public var bmi: Double?
    public var muscleMass: Double?
    public var boneMass: Double?
    public var deviceID: Device.ID?

    public init(
        date: Date,
        weight: Double? = nil,
        percentFat: Double? = nil,
        bmi: Double? = nil,
        muscleMass: Double? = nil,
        boneMass: Double? = nil,
        deviceID: Device.ID? = nil
    ) {
        id = UUID()
        self.date = date
        self.weight = weight
        self.percentFat = percentFat
        self.bmi = bmi
        self.muscleMass = muscleMass
        self.boneMass = boneMass
        self.deviceID = deviceID
    }
}
