import Foundation

/// Consistency vs Intensity (A4): coefficients of variation over the
/// trailing 14 days.
struct ConsistencyResult: Equatable {
    let stepsCV: Double
    let vigorousCV: Double
}
