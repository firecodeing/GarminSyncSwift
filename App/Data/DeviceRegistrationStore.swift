import Domain
import Foundation
import Persistence
import SQLiteData
import Synchronization

/// Registration store backed by the `device_registration` table in the
/// shared SQLite store (Q7).
///
/// Not Main-actor-isolated: the small synchronous accessors are protected by
/// a `Mutex` (available at the iOS 18.0 target) so concurrent threads can
/// read them safely, and the `DatabaseQueue` is GRDB-thread-safe. State
/// changes are published through async streams with thread-safe yield.
///
/// The sync Domain-protocol API reads from the in-memory `StreamState`
/// caches; the caches are seeded from the database row on first access (a
/// synchronous read, so a fresh store never reports stale defaults) and every
/// mutation writes through to the database row.
///
/// `@unchecked Sendable` with a documented safety invariant: every cached
/// value and stream registration is mutex-protected, and the injected
/// `DatabaseQueue` is only touched from the synchronous accessors and
/// commands.
public final class DeviceRegistrationStore: DeviceRegistrationRepository, @unchecked Sendable {
    /// Fixed sentinel id of the single row in `device_registration` (Q7).
    private static let sentinelID: UUID = {
        guard let id = UUID(uuidString: "5EED0000-0000-4000-8000-000000000000") else {
            fatalError("Sentinel registration id must be a valid UUID literal")
        }
        return id
    }()

    private let queue: DatabaseQueue
    private let registrationStorage: StreamState<Bool>
    private let lastDeviceIdStorage: StreamState<UUID?>
    private let loadedMutex = Mutex(false)

    /// `database` injects a pre-configured queue (tests pass an in-memory
    /// one from `PersistenceDatabase.makeQueue()`); when nil, the store
    /// opens the shared App Group store path `SyncPersistenceService` uses
    /// (D1).
    public init(database: DatabaseQueue? = nil) {
        if let database {
            queue = database
        } else {
            guard
                let queue = try? PersistenceDatabase.makeQueue(path: SyncPersistenceService.defaultDatabasePath) else
            {
                fatalError("Failed to create persistence database")
            }
            self.queue = queue
        }
        registrationStorage = StreamState(false)
        lastDeviceIdStorage = StreamState(nil)
    }

    /// Async load step: seeds the caches from the database row (Q7). The
    /// sync accessors lazy-load on first access, so this only warms them;
    /// safe to call multiple times.
    public func load() async {
        ensureLoaded()
    }

    public var isDeviceRegistered: Bool {
        ensureLoaded()
        return registrationStorage.value
    }

    public var isDeviceRegisteredStream: AsyncStream<Bool> {
        ensureLoaded()
        return registrationStorage.stream
    }

    public var lastConnectedDeviceId: UUID? {
        get {
            ensureLoaded()
            return lastDeviceIdStorage.value
        }
        set {
            ensureLoaded()
            lastDeviceIdStorage.value = newValue
            persistState()
        }
    }

    public var lastConnectedDeviceIdStream: AsyncStream<UUID?> {
        ensureLoaded()
        return lastDeviceIdStorage.stream
    }

    public func updateLastConnectedDevice(_ device: GarminDevice?) async {
        lastConnectedDeviceId = device?.id
    }

    public func markDeviceRegistered() async {
        ensureLoaded()
        guard !isDeviceRegistered else { return }
        registrationStorage.value = true
        persistState()
    }

    public func forgetDevice() async {
        ensureLoaded()
        registrationStorage.value = false
        lastDeviceIdStorage.value = nil
        deleteRow()
    }

    /// Deletes the single `device_registration` row, if present. Kept in a
    /// synchronous helper so the queue's synchronous `write` overload is
    /// used (GRDB also offers an async overload that async contexts prefer).
    private func deleteRow() {
        try? queue.write { db in
            if let row = try DeviceRegistration.where { $0.id.eq(Self.sentinelID) }.fetchOne(db) {
                try DeviceRegistration.delete(row).execute(db)
            }
        }
    }

    /// Seeds the caches from the single `device_registration` row once; the
    /// defaults are registered=false and deviceId=nil when no row exists yet.
    /// A failed read leaves `loaded` false so a later access retries instead
    /// of permanently reporting the defaults.
    private func ensureLoaded() {
        loadedMutex.withLock { loaded in
            if loaded { return }
            let fetched: DeviceRegistration?
            do {
                fetched = try queue.read { db in
                    try DeviceRegistration.where { $0.id.eq(Self.sentinelID) }.fetchOne(db)
                }
            } catch {
                return
            }
            registrationStorage.value = fetched?.hasRegisteredDevice ?? false
            lastDeviceIdStorage.value = fetched?.lastConnectedDeviceId.flatMap { UUID(uuidString: $0) }
            loaded = true
        }
    }

    /// Writes both cache values through to the single database row.
    private func persistState() {
        let registered = registrationStorage.value
        let deviceId = lastDeviceIdStorage.value?.uuidString
        try? queue.write { db in
            try Self.upsertRow(
                in: db,
                hasRegisteredDevice: registered,
                lastConnectedDeviceId: deviceId
            )
        }
    }

    private static func upsertRow(
        in db: Database,
        hasRegisteredDevice: Bool,
        lastConnectedDeviceId: String?
    ) throws {
        if var row = try DeviceRegistration.where { $0.id.eq(sentinelID) }.fetchOne(db) {
            row.hasRegisteredDevice = hasRegisteredDevice
            row.lastConnectedDeviceId = lastConnectedDeviceId
            try DeviceRegistration.update(row).execute(db)
        } else {
            try DeviceRegistration.insert {
                DeviceRegistration(
                    id: sentinelID,
                    hasRegisteredDevice: hasRegisteredDevice,
                    lastConnectedDeviceId: lastConnectedDeviceId
                )
            }
            .execute(db)
        }
    }
}
