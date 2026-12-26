import Foundation

/// One watch battery level parsed from a monitoring file: the battery's
/// history over time.
public struct WatchBatterySample: Equatable, Sendable {
    public let timestamp: Date
    public let level: Int

    public init(timestamp: Date, level: Int) {
        self.timestamp = timestamp
        self.level = level
    }
}
