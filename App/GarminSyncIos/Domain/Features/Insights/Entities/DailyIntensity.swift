import Foundation

/// Moderate and vigorous minutes of one day.
struct DailyIntensity: Equatable, Sendable {
    let day: Date
    let moderateMinutes: Double
    let vigorousMinutes: Double
}
