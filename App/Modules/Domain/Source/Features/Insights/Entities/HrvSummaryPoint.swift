import Foundation

/// A watch-reported HRV summary entry mapped to a domain point: the
/// summary's date and its last-night average. The insights pipeline reads
/// nightly HRV from these entries — never from raw samples.
public struct HrvSummaryPoint: Equatable, Sendable {
    public let date: Date
    public let lastNightAverage: Double?

    public init(date: Date, lastNightAverage: Double?) {
        self.date = date
        self.lastNightAverage = lastNightAverage
    }
}
