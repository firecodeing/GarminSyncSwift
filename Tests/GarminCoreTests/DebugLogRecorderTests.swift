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
    func disabledLoggingCreatesNoFile() throws {
        try withTemporaryRecorder { recorder in
            recorder.isEnabled = false
            recorder.record(category: "Sync", level: "log", message: "must not be written")
            #expect(!FileManager.default.fileExists(atPath: recorder.logFileURL.path))
        }
    }

    @Test
    func enabledLoggingAppendsALine() throws {
        try withTemporaryRecorder { recorder in
            recorder.isEnabled = true
            recorder.record(category: "Sync", level: "log", message: "first line")
            recorder.record(category: "Sync", level: "log", message: "second line")
            let data = try Data(contentsOf: recorder.logFileURL)
            let contents = String(decoding: data, as: UTF8.self)
            let lines = contents.split(whereSeparator: \.isNewline)
            #expect(lines.count == 2)
            #expect(lines[0].contains("first line"))
            #expect(lines[1].contains("second line"))
        }
    }

    @Test
    func clearRemovesTheLogFile() throws {
        try withTemporaryRecorder { recorder in
            recorder.isEnabled = true
            recorder.record(category: "Sync", level: "log", message: "to be cleared")
            #expect(FileManager.default.fileExists(atPath: recorder.logFileURL.path))
            recorder.clear()
            #expect(!FileManager.default.fileExists(atPath: recorder.logFileURL.path))
        }
    }

    @Test
    func syncLoggerDisabledCreatesNoFile() throws {
        try withTemporaryRecorder { recorder in
            recorder.isEnabled = false
            let logger = SyncLogger(category: "SyncLoggerTests")
            logger.log("must not be written")
            logger.log(level: .info, "must not be written")
            logger.debug("must not be written")
            logger.error("must not be written")
            logger.warning("must not be written")
            #expect(!FileManager.default.fileExists(atPath: recorder.logFileURL.path))
        }
    }

    @Test
    func syncLoggerEnabledAppendsALinePerCall() throws {
        try withTemporaryRecorder { recorder in
            recorder.isEnabled = true
            let logger = SyncLogger(category: "SyncLoggerTests")
            logger.log("first line")
            logger.log(level: .info, "second line")
            logger.debug("third line")
            logger.error("fourth line")
            logger.warning("fifth line")
            let data = try Data(contentsOf: recorder.logFileURL)
            let contents = String(decoding: data, as: UTF8.self)
            let lines = contents.split(whereSeparator: \.isNewline)
            #expect(lines.count == 5)
            #expect(lines[0].contains("first line"))
            #expect(lines[1].contains("second line"))
            #expect(lines[2].contains("third line"))
            #expect(lines[3].contains("fourth line"))
            #expect(lines[4].contains("fifth line"))
        }
    }

    /// Runs `body` against the shared recorder redirected into a fresh
    /// temporary directory, restoring the recorder's prior enabled state
    /// and directory override afterwards.
    private func withTemporaryRecorder(
        _ body: (DebugLogRecorder) throws -> Void
    ) throws {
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
        try body(recorder)
    }
}
