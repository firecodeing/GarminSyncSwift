import Foundation
import GarminCore

// sourcery: AutoMockable
@MainActor
protocol GarminSyncPersistenceRepository: AnyObject {
    /// Persists the parsed content of a downloaded FIT file. Throws when the
    /// persist section fails, so the sync service can emit the transient
    /// persist-failure alert and leave the item unsynced (FLAG-9).
    func persist(_ result: FitParseResult, deviceId: String, deviceName: String) async throws
    func persistedStats(deviceId: String) -> (batteryLevel: Int?, lastSyncDate: Date?)
    func recordBatteryLevel(_ percent: Int, deviceId: String, deviceName: String)
    func recordSync(deviceId: String, deviceName: String)
}
