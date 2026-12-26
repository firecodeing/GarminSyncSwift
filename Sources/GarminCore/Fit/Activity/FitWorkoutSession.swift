import FITSwiftSDK
import Foundation

public struct FitWorkoutSession: Equatable, Sendable {
    public let startTime: Date?
    public let endTime: Date?
    public let sport: Sport?
    public let subSport: SubSport?
    public let totalDistance: Double?
    public let totalElapsedTime: Double?
    public let averageHeartRate: UInt8?
    public let maxHeartRate: UInt8?
    public let totalCalories: UInt16?
    public let averageSpeed: Double?
    public let maxSpeed: Double?
    public let averagePower: UInt16?
    public let maxPower: UInt16?
    public let normalizedPower: UInt16?
    public let averageCadence: UInt8?
    public let totalAscent: UInt16?
    public let totalDescent: UInt16?
    public let totalTrainingEffect: Double?
    public let trainingStressScore: Double?
    public let intensityFactor: Double?

    public init(
        startTime: Date?,
        endTime: Date?,
        sport: Sport?,
        totalDistance: Double?,
        totalElapsedTime: Double?,
        averageHeartRate: UInt8?,
        maxHeartRate: UInt8?,
        totalCalories: UInt16?,
        subSport: SubSport? = nil,
        averageSpeed: Double? = nil,
        maxSpeed: Double? = nil,
        averagePower: UInt16? = nil,
        maxPower: UInt16? = nil,
        normalizedPower: UInt16? = nil,
        averageCadence: UInt8? = nil,
        totalAscent: UInt16? = nil,
        totalDescent: UInt16? = nil,
        totalTrainingEffect: Double? = nil,
        trainingStressScore: Double? = nil,
        intensityFactor: Double? = nil
    ) {
        self.startTime = startTime
        self.endTime = endTime
        self.sport = sport
        self.subSport = subSport
        self.totalDistance = totalDistance
        self.totalElapsedTime = totalElapsedTime
        self.averageHeartRate = averageHeartRate
        self.maxHeartRate = maxHeartRate
        self.totalCalories = totalCalories
        self.averageSpeed = averageSpeed
        self.maxSpeed = maxSpeed
        self.averagePower = averagePower
        self.maxPower = maxPower
        self.normalizedPower = normalizedPower
        self.averageCadence = averageCadence
        self.totalAscent = totalAscent
        self.totalDescent = totalDescent
        self.totalTrainingEffect = totalTrainingEffect
        self.trainingStressScore = trainingStressScore
        self.intensityFactor = intensityFactor
    }

    public var sportName: String? {
        sport.map { String(describing: $0) }
    }
}
