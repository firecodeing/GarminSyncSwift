import Domain
import Foundation
import Persistence
import SQLiteData

/// Actor-isolated watch battery history queries over the persisted
/// monitoring-file battery samples.
extension SyncPersistenceService: BatteryHistoryRepository {
    public func batterySamples(deviceId: String, since: Date) async -> [WatchBatterySample] {
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return [] }
        return fetchRows(
            BatterySampleEntry.where { $0.deviceID.eq(uuid) && $0.timestamp >= since }
                .order { $0.timestamp.asc() }
        ).compactMap { entry -> WatchBatterySample? in
            guard let level = entry.level else { return nil }
            return WatchBatterySample(timestamp: entry.timestamp, level: level)
        }
    }
}
