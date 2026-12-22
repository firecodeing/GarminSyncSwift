import Foundation

/// One daily value of a chart series.
struct DailyValue: Equatable {
    let day: Date
    let value: Double
}
