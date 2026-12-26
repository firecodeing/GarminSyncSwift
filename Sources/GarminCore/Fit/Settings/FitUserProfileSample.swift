import FITSwiftSDK
import Foundation

/// The user profile from the watch's SETTINGS FIT file: the physical
/// characteristics and heart-rate limits the user configured — age,
/// height, weight, resting heart rate, and the maximum heart rates the
/// watch itself uses for zone calculations.
public struct FitUserProfileSample: Equatable, Sendable {
    public let date: Date?
    public let gender: Gender?
    public let age: UInt8?
    public let height: Double?
    public let weight: Double?
    public let restingHeartRate: UInt8?
    public let maxHeartRate: UInt8?
    public let maxRunningHeartRate: UInt8?
    public let maxBikingHeartRate: UInt8?

    public init(
        date: Date?,
        gender: Gender?,
        age: UInt8?,
        height: Double?,
        weight: Double?,
        restingHeartRate: UInt8?,
        maxHeartRate: UInt8?,
        maxRunningHeartRate: UInt8?,
        maxBikingHeartRate: UInt8?
    ) {
        self.date = date
        self.gender = gender
        self.age = age
        self.height = height
        self.weight = weight
        self.restingHeartRate = restingHeartRate
        self.maxHeartRate = maxHeartRate
        self.maxRunningHeartRate = maxRunningHeartRate
        self.maxBikingHeartRate = maxBikingHeartRate
    }
}
