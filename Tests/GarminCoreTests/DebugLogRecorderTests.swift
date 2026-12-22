/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios.

 This file is part of Gadgetbridge, ported under the terms of the
 GNU Affero General Public License as published by the Free Software
 Foundation, either version 3 of the License, or (at your option) any
 later version.

 This program is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU Affero General Public License for more details.

 You should have received a copy of the GNU Affero General Public License
 along with this program.  If not, see <https://www.gnu.org/licenses/>. */

import Foundation
import OSLog
import Testing
@testable import GarminCore

@Suite(.serialized)
struct DebugLogRecorderTests {
    @Test
    func disabledLoggingCreatesNoFile() async throws {
        try await withTemporaryRecorder { recorder in
            recorder.isEnabled = false
            recorder.record(category: "Sync", level: "log", message: "must not be written")
            await recorder.flushForTesting()
            #expect(!FileManager.default.fileExists(atPath: recorder.logFileURL.path))
        }
    }

    @Test
    func enabledLoggingAppendsALine() async throws {
        try await withTemporaryRecorder { recorder in
            recorder.isEnabled = true
            // Unique category: other suites run in parallel and may record
            // their own lines into the shared recorder while it is enabled;
            // assertions filter on this test's category.
            let category = "EnabledLogging-\(UUID().uuidString)"
            recorder.record(category: category, level: "log", message: "first line")
            recorder.record(category: category, level: "log", message: "second line")
            await recorder.flushForTesting()
            let lines = try Self.markedLines(at: recorder.logFileURL, category: category)
            #expect(lines.count == 2)
            #expect(lines[0].contains("first line"))
            #expect(lines[1].contains("second line"))
        }
    }

    @Test
    func recordDefersFileIOOffTheCallingThread() async throws {
        try await withTemporaryRecorder { recorder in
            recorder.isEnabled = true
            let category = "DeferredWrite-\(UUID().uuidString)"
            // Occupy the dedicated file executor so no flush can run while
            // the assertion below executes: record() must not have performed
            // any file I/O on the calling thread.
            let gate = DispatchSemaphore(value: 0)
            recorder.enqueueOnFileExecutorForTesting { gate.wait() }
            recorder.record(category: category, level: "log", message: "deferred write")
            #expect(!FileManager.default.fileExists(atPath: recorder.logFileURL.path))
            gate.signal()
            await recorder.flushForTesting()
            let lines = try Self.markedLines(at: recorder.logFileURL, category: category)
            #expect(lines.count == 1)
            #expect(lines[0].contains("deferred write"))
        }
    }

    @Test
    func clearRemovesTheLogFile() async throws {
        try await withTemporaryRecorder { recorder in
            recorder.isEnabled = true
            let category = "ClearRemoves-\(UUID().uuidString)"
            recorder.record(category: category, level: "log", message: "to be cleared")
            await recorder.flushForTesting()
            #expect(FileManager.default.fileExists(atPath: recorder.logFileURL.path))
            recorder.clear()
            await recorder.flushForTesting()
            // A parallel suite may record its own line after the clear; the
            // guarantee is that this test's line is gone.
            let lines = try Self.markedLines(at: recorder.logFileURL, category: category)
            #expect(lines.isEmpty)
        }
    }

    @Test
    func clearDropsBufferedLines() async throws {
        try await withTemporaryRecorder { recorder in
            recorder.isEnabled = true
            let category = "ClearDrops-\(UUID().uuidString)"
            recorder.record(category: category, level: "log", message: "buffered")
            recorder.clear()
            await recorder.flushForTesting()
            let lines = try Self.markedLines(at: recorder.logFileURL, category: category)
            #expect(lines.isEmpty)
        }
    }

    @Test
    func syncLoggerDisabledCreatesNoFile() async throws {
        try await withTemporaryRecorder { recorder in
            recorder.isEnabled = false
            let logger = SyncLogger(category: "SyncLoggerTests")
            logger.log("must not be written")
            logger.log(level: .info, "must not be written")
            logger.debug("must not be written")
            logger.error("must not be written")
            logger.warning("must not be written")
            await recorder.flushForTesting()
            #expect(!FileManager.default.fileExists(atPath: recorder.logFileURL.path))
        }
    }

    @Test
    func syncLoggerEnabledAppendsALinePerCall() async throws {
        try await withTemporaryRecorder { recorder in
            recorder.isEnabled = true
            let category = "SyncLoggerEnabled-\(UUID().uuidString)"
            let logger = SyncLogger(category: category)
            logger.log("first line")
            logger.log(level: .info, "second line")
            logger.debug("third line")
            logger.error("fourth line")
            logger.warning("fifth line")
            await recorder.flushForTesting()
            let lines = try Self.markedLines(at: recorder.logFileURL, category: category)
            #expect(lines.count == 5)
            #expect(lines[0].contains("first line"))
            #expect(lines[1].contains("second line"))
            #expect(lines[2].contains("third line"))
            #expect(lines[3].contains("fourth line"))
            #expect(lines[4].contains("fifth line"))
        }
    }

    /// The log lines recorded under `category`, or an empty list when the
    /// log file does not exist.
    private static func markedLines(at url: URL, category: String) throws -> [String] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let contents = String(decoding: try Data(contentsOf: url), as: UTF8.self)
        return contents.split(whereSeparator: \.isNewline).filter { $0.contains(category) }.map(String.init)
    }

    /// Runs `body` against the shared recorder redirected into a fresh
    /// temporary directory, restoring the recorder's prior enabled state
    /// and directory override afterwards. The body is awaited through the
    /// file-executor barrier before the override is restored, so no flush
    /// can write into the real log directory afterwards.
    private func withTemporaryRecorder(
        _ body: (DebugLogRecorder) async throws -> Void
    ) async throws {
        let recorder = DebugLogRecorder.shared
        let priorEnabled = recorder.isEnabled
        let priorOverride = recorder.directoryOverride
        let temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: temporaryDirectory,
            withIntermediateDirectories: true
        )
        recorder.directoryOverride = temporaryDirectory
        defer {
            recorder.isEnabled = priorEnabled
            recorder.directoryOverride = priorOverride
            try? FileManager.default.removeItem(at: temporaryDirectory)
        }
        try await body(recorder)
        await recorder.flushForTesting()
    }
}
