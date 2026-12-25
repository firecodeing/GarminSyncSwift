import Domain
import Foundation
import Persistence

/// Actor-isolated watch battery history queries over the persisted
/// monitoring-file battery samples.
extension SyncPersistenceService: BatteryHistoryRepository {
    public func batterySamples(deviceId: String, since: Date) async -> [WatchBatterySample] {
        fetchRows(BatterySampleEntry.self, deviceId: deviceId, deviceIDKeyPath: \.deviceID)
            .filter { $0.timestamp >= since && $0.level != nil }
            .sorted { $0.timestamp < $1.timestamp }
            .compactMap { entry -> WatchBatterySample? in
                guard let level = entry.level else { return nil }
                return WatchBatterySample(timestamp: entry.timestamp, level: level)
            }
    }
}
