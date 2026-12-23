import Foundation

/// One date/value point of a chart series.
struct ChartPoint: Equatable, Sendable {
    let date: Date
    let value: Double
}
