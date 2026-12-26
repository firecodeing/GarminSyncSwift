import Foundation

/// Moderate and vigorous minutes of one day.
public struct DailyIntensity: Equatable, Sendable {
    public let day: Date
    public let moderateMinutes: Double
    public let vigorousMinutes: Double
}
