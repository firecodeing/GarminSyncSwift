/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift port for garmin_sync_ios.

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

/// File-backed debug logging for on-watch diagnosis sessions.
///
/// `os.Logger` output only lives in the console while Xcode or the system
/// log stream is attached. ``DebugLogRecorder`` additionally appends every
/// log line to a file under Application Support, but only while ``isEnabled``
/// is set — the app exposes a persisted toggle in Settings, so a debug
/// session can be switched on, the app rebuilt or relaunched, and the log
/// file shared afterwards. Recording never throws and never blocks the sync
/// path: a failing write is dropped silently.
public final class DebugLogRecorder: @unchecked Sendable {
    public static let shared = DebugLogRecorder()
    /// UserDefaults key backing the Settings toggle for debug logging.
    public static let enabledDefaultsKey = "debugLoggingEnabled"

    private let lock = NSLock()
    private var enabledStorage = false
    /// Test hook: redirects the log file into a temporary directory.
    internal var directoryOverride: URL?
    /// Rotation threshold: one backup file is kept, older history is dropped.
    private let maxFileSize = 4 * 1024 * 1024

    private init() {}

    /// Whether debug logging is enabled. Defaults to off; the app sets this
    /// from the persisted Settings toggle at launch. When off, `SyncLogger`
    /// writes neither to os.log nor to the log file.
    public var isEnabled: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            return enabledStorage
        }
        set {
            lock.lock()
            enabledStorage = newValue
            lock.unlock()
        }
    }

    /// The file every enabled log line is appended to.
    public var logFileURL: URL {
        let directory = directoryOverride ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DebugLogs", isDirectory: true)
        return directory.appendingPathComponent("sync.log")
    }

    /// Appends one line. Safe to call from any queue at any time; a no-op
    /// while disabled.
    public func record(category: String, level: String, message: String) {
        lock.lock()
        defer { lock.unlock() }
        guard enabledStorage else { return }
        let url = logFileURL
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            rotateIfNeeded(url)
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            let line = "\(formatter.string(from: Date())) | \(category) | \(level) | \(message)\n"
            if FileManager.default.fileExists(atPath: url.path) {
                let handle = try FileHandle(forWritingTo: url)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: Data(line.utf8))
            } else {
                try Data(line.utf8).write(to: url, options: .atomic)
            }
        } catch {
            // A logging failure must never surface in the sync path.
        }
    }

    /// Deletes the log file and its rotation backup.
    public func clear() {
        lock.lock()
        defer { lock.unlock() }
        let url = logFileURL
        try? FileManager.default.removeItem(at: url)
        try? FileManager.default.removeItem(at: url.appendingPathExtension("1"))
    }

    private func rotateIfNeeded(_ url: URL) {
        guard
            let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
            let size = attributes[.size] as? Int,
            size > maxFileSize else { return }
        let backup = url.appendingPathExtension("1")
        try? FileManager.default.removeItem(at: backup)
        try? FileManager.default.moveItem(at: url, to: backup)
    }
}

/// Drop-in replacement for `os.Logger` that writes to os.log and records
/// every line to ``DebugLogRecorder`` while debugging is enabled. While
/// disabled, it produces no os.log/console output and no file writes. The
/// call shape matches the os.Logger methods used in this codebase (`log`,
/// `log(level:)`, `debug`, `error`, `warning`, with optional `privacy:`), so
/// existing call sites keep working unchanged.
public final class SyncLogger: @unchecked Sendable {
    /// Privacy choices for the os.log copy of a message.
    public enum Privacy: Sendable {
        case auto
        case `public`
        case `private`
        case sensitive
    }

    private let base: Logger
    private let category: String

    public init(category: String) {
        self.category = category
        base = Logger(subsystem: "com.garminsync.GarminSyncIos", category: category)
    }

    public func log(_ message: String, privacy: Privacy = .auto) {
        guard DebugLogRecorder.shared.isEnabled else { return }
        writeToOSLog(level: .default, message: message, privacy: privacy)
        DebugLogRecorder.shared.record(category: category, level: "log", message: message)
    }

    public func log(level: OSLogType, _ message: String, privacy: Privacy = .auto) {
        guard DebugLogRecorder.shared.isEnabled else { return }
        writeToOSLog(level: level, message: message, privacy: privacy)
        DebugLogRecorder.shared.record(category: category, level: Self.levelName(level), message: message)
    }

    public func debug(_ message: String, privacy: Privacy = .auto) {
        guard DebugLogRecorder.shared.isEnabled else { return }
        writeToOSLog(level: .debug, message: message, privacy: privacy)
        DebugLogRecorder.shared.record(category: category, level: "debug", message: message)
    }

    public func error(_ message: String, privacy: Privacy = .auto) {
        guard DebugLogRecorder.shared.isEnabled else { return }
        writeToOSLog(level: .error, message: message, privacy: privacy)
        DebugLogRecorder.shared.record(category: category, level: "error", message: message)
    }

    public func warning(_ message: String, privacy: Privacy = .auto) {
        guard DebugLogRecorder.shared.isEnabled else { return }
        writeToOSLog(level: .error, message: message, privacy: privacy)
        DebugLogRecorder.shared.record(category: category, level: "warning", message: message)
    }

    private func writeToOSLog(level: OSLogType, message: String, privacy: Privacy) {
        switch privacy {
        case .auto:
            base.log(level: level, "\(message, privacy: .auto)")
        case .public:
            base.log(level: level, "\(message, privacy: .public)")
        case .private:
            base.log(level: level, "\(message, privacy: .private)")
        case .sensitive:
            base.log(level: level, "\(message, privacy: .sensitive)")
        }
    }

    private static func levelName(_ level: OSLogType) -> String {
        switch level {
        case .default: return "log"
        case .info: return "info"
        case .debug: return "debug"
        case .error: return "error"
        case .fault: return "fault"
        default: return "log"
        }
    }
}
