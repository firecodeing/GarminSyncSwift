import Foundation
import GarminCore

// sourcery: AutoMockable
/// Persistence repository contract. Every method is `async`: the
/// conforming persistence owner is an actor that solely owns the SwiftData
/// `ModelContext`, and only `Sendable` domain entities cross the boundary.
protocol GarminSyncPersistenceRepository: AnyObject, Sendable {
    /// Persists the parsed content of a downloaded FIT file. Throws when the
    /// persist section fails, so the sync service can emit the transient
    /// persist-failure alert and leave the item unsynced (FLAG-9).
    func persist(_ result: FitParseResult, deviceId: String, deviceName: String) async throws
    func persistedStats(deviceId: String) async -> (batteryLevel: Int?, lastSyncDate: Date?)
    func recordBatteryLevel(_ percent: Int, deviceId: String, deviceName: String) async
    func recordSync(deviceId: String, deviceName: String) async
}
