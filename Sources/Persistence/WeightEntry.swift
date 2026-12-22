#if canImport(SwiftData)
import Foundation
import SwiftData

@available(iOS 17, macOS 14, *)
@Model
public final class WeightEntry {
    public var date: Date
    public var weight: Double?
    public var percentFat: Double?
    public var bmi: Double?
    public var muscleMass: Double?
    public var boneMass: Double?
    @Relationship
    public var device: Device?

    public init(
        date: Date,
        weight: Double? = nil,
        percentFat: Double? = nil,
        bmi: Double? = nil,
        muscleMass: Double? = nil,
        boneMass: Double? = nil,
        device: Device? = nil
    ) {
        self.date = date
        self.weight = weight
        self.percentFat = percentFat
        self.bmi = bmi
        self.muscleMass = muscleMass
        self.boneMass = boneMass
        self.device = device
    }
}
#endif
