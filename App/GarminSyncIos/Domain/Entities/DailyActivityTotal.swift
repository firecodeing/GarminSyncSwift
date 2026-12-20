import Foundation

struct DailyActivityTotal: Equatable {
    /// Start of the calendar day the totals belong to.
    let date: Date
    let steps: Int?
    let calories: Double?
}
