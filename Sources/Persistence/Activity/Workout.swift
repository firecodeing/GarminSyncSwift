import Foundation
import SQLiteData

@Table("workouts")
public struct Workout: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var title: String
    public var sport: String?
    public var subSport: String?
    public var startDate: Date
    public var endDate: Date?
    public var distance: Double?
    public var duration: TimeInterval?
    public var averageHeartRate: Int?
    public var maxHeartRate: Int?
    public var calories: Int?
    public var averageSpeed: Double?
    public var maxSpeed: Double?
    public var averagePower: Int?
    public var maxPower: Int?
    public var normalizedPower: Int?
    public var averageCadence: Int?
    public var totalAscent: Int?
    public var totalDescent: Int?
    public var totalTrainingEffect: Double?
    public var trainingStressScore: Double?
    public var intensityFactor: Double?
    public var deviceID: Device.ID?

    public init(
        title: String,
        startDate: Date,
        sport: String? = nil,
        subSport: String? = nil,
        endDate: Date? = nil,
        distance: Double? = nil,
        duration: TimeInterval? = nil,
        averageHeartRate: Int? = nil,
        maxHeartRate: Int? = nil,
        calories: Int? = nil,
        averageSpeed: Double? = nil,
        maxSpeed: Double? = nil,
        averagePower: Int? = nil,
        maxPower: Int? = nil,
        normalizedPower: Int? = nil,
        averageCadence: Int? = nil,
        totalAscent: Int? = nil,
        totalDescent: Int? = nil,
        totalTrainingEffect: Double? = nil,
        trainingStressScore: Double? = nil,
        intensityFactor: Double? = nil,
        deviceID: Device.ID? = nil
    ) {
        id = UUID()
        self.title = title
        self.startDate = startDate
        self.sport = sport
        self.subSport = subSport
        self.endDate = endDate
        self.distance = distance
        self.duration = duration
        self.averageHeartRate = averageHeartRate
        self.maxHeartRate = maxHeartRate
        self.calories = calories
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
        self.deviceID = deviceID
    }
}
