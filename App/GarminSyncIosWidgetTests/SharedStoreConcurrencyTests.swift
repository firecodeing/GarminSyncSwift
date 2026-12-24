import Foundation
import Persistence
import SQLiteData
import Testing

/// R3.6: the shared store is opened in WAL journal mode with a retry busy
/// mode for file-backed queues, so a read on a second queue against the same
/// file succeeds while a write transaction is held open on the first queue
/// (cross-process app-write/widget-read, A5).
struct SharedStoreConcurrencyTests {
    @Test
    func crossQueueReadDuringWriteTransactionSucceeds() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("persistence-wal-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let fileURL = directory.appendingPathComponent("persistence.sqlite")

        let writer = try PersistenceDatabase.makeQueue(path: fileURL.path)
        let reader = try PersistenceDatabase.makeQueue(path: fileURL.path)

        // The writer holds an open write transaction (uncommitted insert)
        // while the second queue reads the same file: WAL lets the read
        // succeed against the last committed snapshot instead of failing
        // with an immediate SQLITE_BUSY.
        let countDuringWrite = try writer.write { db in
            try Device.insert { Device(deviceId: "device-1", name: "Test Watch") }.execute(db)
            return try reader.read { readDb in
                try Device.all.fetchAll(readDb).count
            }
        }
        #expect(countDuringWrite == 0)

        // After the write commits, the reader sees the row.
        let countAfterCommit = try reader.read { readDb in
            try Device.all.fetchAll(readDb).count
        }
        #expect(countAfterCommit == 1)
    }
}
