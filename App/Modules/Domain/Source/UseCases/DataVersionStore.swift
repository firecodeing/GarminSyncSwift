import Foundation
import Synchronization

/// Monotonic data-change counter, bumped by the persistence layer after
/// every write (sync, FIT import, debug seed). Snapshot caches compare
/// their entry's version against the current one: a recompute happens only
/// when the store changed since the snapshot was built, so repeated
/// screen appearances cost no database work between writes.
public final class DataVersionStore: Sendable {
    private let version = Mutex(0)

    public init() {}

    /// The current data version.
    public var value: Int {
        version.withLock { $0 }
    }

    /// Records that persisted data changed.
    public func bump() {
        version.withLock { $0 += 1 }
    }
}

/// Single-entry snapshot cache for a use case's aggregate: the snapshot
/// of one key (e.g. "device-uuid | day") is returned until either the key
/// changes or the data version bumps, then it is recomputed once.
/// Screens re-appearing between writes get the cached snapshot at zero
/// database cost; the first load after a sync pays the aggregation once.
public actor SnapshotCache<Value: Sendable> {
    private struct Entry {
        let version: Int
        let value: Value
    }

    private var key: String?
    private var entry: Entry?
    private let version: DataVersionStore

    public init(version: DataVersionStore) {
        self.version = version
    }

    /// The cached snapshot for `key` when it is still current, or the
    /// freshly computed one. `compute` runs on the caller's executor; the
    /// entry is stored under `key` with the data version captured before
    /// the compute, so a write landing mid-compute invalidates it.
    public func value(forKey key: String, compute: @escaping @Sendable () async -> Value) async -> Value {
        if let entry, self.key == key, entry.version == version.value {
            return entry.value
        }
        let capturedVersion = version.value
        let value = await compute()
        self.key = key
        entry = Entry(version: capturedVersion, value: value)
        return value
    }
}
