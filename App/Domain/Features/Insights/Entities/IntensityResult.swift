import Foundation

/// Intensity Distribution (A2): vigorous share of weekly minutes.
public struct IntensityResult: Equatable, Sendable {
    /// Vigorous share of total minutes in percent.
    public let vigorousPercent: Double
    public let totalModerateMinutes: Double
    public let totalVigorousMinutes: Double
}
