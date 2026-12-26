import Foundation
import SQLiteData

/// The user profile from the watch's SETTINGS file: heart-rate limits and
/// physical characteristics. Replaced wholesale on every settings sync.
@Table("user_profile_entries")
public struct UserProfileEntry: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var date: Date?
    public var gender: String?
    public var age: Int?
    public var height: Double?
    public var weight: Double?
    public var restingHeartRate: Int?
    public var maxHeartRate: Int?
    public var maxRunningHeartRate: Int?
    public var maxBikingHeartRate: Int?
    public var deviceID: Device.ID?

    public init(
        date: Date? = nil,
        gender: String? = nil,
        age: Int? = nil,
        height: Double? = nil,
        weight: Double? = nil,
        restingHeartRate: Int? = nil,
        maxHeartRate: Int? = nil,
        maxRunningHeartRate: Int? = nil,
        maxBikingHeartRate: Int? = nil,
        deviceID: Device.ID? = nil
    ) {
        id = UUID()
        self.date = date
        self.gender = gender
        self.age = age
        self.height = height
        self.weight = weight
        self.restingHeartRate = restingHeartRate
        self.maxHeartRate = maxHeartRate
        self.maxRunningHeartRate = maxRunningHeartRate
        self.maxBikingHeartRate = maxBikingHeartRate
        self.deviceID = deviceID
    }
}
