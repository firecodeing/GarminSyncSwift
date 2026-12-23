import Foundation

public struct ExportedWeightSample: Equatable, Sendable {
    public let date: Date?
    public let weight: Double?
    public let percentFat: Double?
    public let bmi: Double?
    public let muscleMass: Double?
    public let boneMass: Double?

    public init(
        date: Date?,
        weight: Double?,
        percentFat: Double?,
        bmi: Double?,
        muscleMass: Double?,
        boneMass: Double?
    ) {
        self.date = date
        self.weight = weight
        self.percentFat = percentFat
        self.bmi = bmi
        self.muscleMass = muscleMass
        self.boneMass = boneMass
    }
}
