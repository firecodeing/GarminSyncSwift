import Foundation

/// One date/value point of a chart series.
public struct ChartPoint: Equatable, Sendable {
    public let date: Date
    public let value: Double
}
