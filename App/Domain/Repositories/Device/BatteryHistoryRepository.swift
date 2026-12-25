import Foundation

// sourcery: AutoMockable
public protocol BatteryHistoryRepository: Sendable {
    /// Watch battery samples at or after `since`, ascending by timestamp.
    func batterySamples(deviceId: String, since: Date) async -> [WatchBatterySample]
}
