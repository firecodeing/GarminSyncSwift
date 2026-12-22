import Foundation

/// Intensity Distribution (A2): vigorous share of weekly minutes.
struct IntensityResult: Equatable, Sendable {
    /// Vigorous share of total minutes in percent.
    let vigorousPercent: Double
    let totalModerateMinutes: Double
    let totalVigorousMinutes: Double
}
