import Domain
import Foundation
import GarminCore
import GarminEntities

// sourcery: AutoMockable
/// Persistence repository contract. Every method is `async`: the
/// conforming persistence owner is an actor that solely owns the SQLite
/// database queue, and only `Sendable` domain entities cross the boundary.
public protocol GarminSyncPersistenceRepository: AnyObject, Sendable {
    /// Persists the parsed content of a downloaded FIT file. Throws when the
    /// persist section fails, so the sync service can emit the transient
    /// persist-failure alert and leave the item unsynced (FLAG-9).
    func persist(_ result: FitParseResult, deviceId: String, deviceName: String) async throws
    /// Persists the parsed content of an imported FIT file without a device
    /// link (standalone domain). Reachable only through the explicit
    /// "No device" choice in the import device picker.
    func persistStandalone(_ result: FitParseResult) async throws
    /// Every device row stored in the local database, as Sendable DTOs,
    /// for the import device picker.
    func knownDevices() async -> [DeviceInfo]
    func persistedStats(deviceId: String) async -> (batteryLevel: Int?, lastSyncDate: Date?)
    func recordBatteryLevel(_ percent: Int, deviceId: String, deviceName: String) async
    func recordSync(deviceId: String, deviceName: String) async
}
