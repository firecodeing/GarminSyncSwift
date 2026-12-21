import Foundation

struct ExportedWeightSample: Equatable, Sendable {
    let date: Date?
    let weight: Double?
    let percentFat: Double?
    let bmi: Double?
    let muscleMass: Double?
    let boneMass: Double?

    init(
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
