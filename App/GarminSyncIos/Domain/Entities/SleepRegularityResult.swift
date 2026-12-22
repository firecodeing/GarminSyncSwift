import Foundation

/// Sleep Regularity (S4): spread of sleep start times over the trailing
/// 14 nights.
struct SleepRegularityResult: Equatable {
    /// Population standard deviation of start times, in minutes since midnight.
    let startTimeStdDevMinutes: Double
    let nightCount: Int
}
