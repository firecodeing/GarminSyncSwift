import Foundation

/// Consistency vs Intensity (A4): coefficients of variation over the
/// trailing 14 days.
public struct ConsistencyResult: Equatable, Sendable {
    public let stepsCV: Double
    public let vigorousCV: Double
}
