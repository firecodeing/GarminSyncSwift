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
/// file shared afterwards.
///
/// Concurrency model: `record` never performs file I/O on the calling
/// thread. Lines are formatted and appended to a lock-protected buffer;
/// a dedicated serial executor (``fileQueue``) drains the buffer and writes
/// to disk, so enabling the Settings toggle never stalls the UI or the
/// sync path. Recording never throws and a failing write is dropped
/// silently. All mutable state lives behind an `NSLock`, so the recorder is
/// `@unchecked Sendable`. `NSLock` is used instead of
/// `Synchronization.Mutex` because the package also builds for macOS,
/// where `Mutex` requires macOS 15.0 while the package declares no macOS
/// deployment target.
public final class DebugLogRecorder: @unchecked Sendable {
    public static let shared = DebugLogRecorder()
    /// UserDefaults key backing the Settings toggle for debug logging.
    public static let enabledDefaultsKey = "debugLoggingEnabled"

    private struct State: Sendable {
        var enabled = false
        /// Test hook: redirects the log file into a temporary directory.
        var directoryOverride: URL?
        /// Lines recorded but not yet flushed to disk.
        var pendingLines: [String] = []
        /// Whether a flush is already queued on the file executor.
        var flushScheduled = false
    }

    private let stateLock = NSLock()
    private var state = State()
    /// Dedicated serial executor for every file operation (flush, rotation,
    /// clear). Serial, so flushes and clears keep their enqueue order.
    private let fileQueue = DispatchQueue(label: "com.garminsync.debuglog.file")
    /// Rotation threshold: one backup file is kept, older history is dropped.
    private let maxFileSize = 4 * 1024 * 1024

    private init() {}

    /// Runs `body` with exclusive access to the recorder state.
    private func withState<T>(_ body: (inout State) -> T) -> T {
        stateLock.lock()
        defer { stateLock.unlock() }
        return body(&state)
    }

    /// Whether debug logging is enabled. Defaults to off; the app sets this
    /// from the persisted Settings toggle at launch. When off, `SyncLogger`
    /// writes neither to os.log nor to the log file.
    public var isEnabled: Bool {
        get { withState { $0.enabled } }
        set { withState { $0.enabled = newValue } }
    }

    /// Test hook: redirects the log file into a temporary directory.
    internal var directoryOverride: URL? {
        get { withState { $0.directoryOverride } }
        set { withState { $0.directoryOverride = newValue } }
    }

    /// The file every enabled log line is appended to.
    public var logFileURL: URL {
        let directory = directoryOverride ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DebugLogs", isDirectory: true)
        return directory.appendingPathComponent("sync.log")
    }

    /// Appends one line. Safe to call from any queue at any time; a no-op
    /// while disabled. The line is buffered under the mutex and flushed to
    /// disk on the dedicated file executor — no file I/O happens on the
    /// calling thread.
    public func record(category: String, level: String, message: String) {
        let line = Self.formatLine(category: category, level: level, message: message)
        var shouldFlush = false
        withState { storage in
            guard storage.enabled else { return }
            storage.pendingLines.append(line)
            if !storage.flushScheduled {
                storage.flushScheduled = true
                shouldFlush = true
            }
        }
        guard shouldFlush else { return }
        fileQueue.async { [self] in flushPendingLines() }
    }

    /// Deletes the log file and its rotation backup, and drops any buffered
    /// lines. The file removal runs on the dedicated file executor, after
    /// any flush queued before this call.
    public func clear() {
        withState { $0.pendingLines = [] }
        fileQueue.async { [self] in
            let url = logFileURL
            try? FileManager.default.removeItem(at: url)
            try? FileManager.default.removeItem(at: url.appendingPathExtension("1"))
        }
    }

    private static func formatLine(category: String, level: String, message: String) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return "\(formatter.string(from: Date())) | \(category) | \(level) | \(message)\n"
    }

    /// Drains the buffered lines and appends them to the log file. Runs only
    /// on ``fileQueue`` — the single place where file I/O happens.
    private func flushPendingLines() {
        var lines: [String] = []
        withState { storage in
            lines = storage.pendingLines
            storage.pendingLines = []
            storage.flushScheduled = false
        }
        guard !lines.isEmpty else { return }
        let url = logFileURL
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            rotateIfNeeded(url)
            let data = Data(lines.joined().utf8)
            if FileManager.default.fileExists(atPath: url.path) {
                let handle = try FileHandle(forWritingTo: url)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
            } else {
                try data.write(to: url, options: .atomic)
            }
        } catch {
            // A logging failure must never surface in the sync path.
        }
    }

    /// Must be called on ``fileQueue``.
    private func rotateIfNeeded(_ url: URL) {
        guard
            let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
            let size = attributes[.size] as? Int,
            size > maxFileSize else { return }
        let backup = url.appendingPathExtension("1")
        try? FileManager.default.removeItem(at: backup)
        try? FileManager.default.moveItem(at: url, to: backup)
    }

    // MARK: - Test hooks

    /// Test hook: suspends until every file operation queued on the
    /// dedicated file executor so far (flushes and clears) has completed,
    /// so tests can assert on the file contents deterministically.
    internal func flushForTesting() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            fileQueue.async { continuation.resume() }
        }
    }

    /// Test hook: enqueues `work` on the dedicated file executor without
    /// waiting for it, so a test can occupy the executor and prove that
    /// `record` performs no file I/O on the calling thread.
    internal func enqueueOnFileExecutorForTesting(_ work: @escaping () -> Void) {
        fileQueue.async(execute: DispatchWorkItem(block: work))
    }
}

/// Drop-in replacement for `os.Logger` that writes to os.log and records
/// every line to ``DebugLogRecorder`` while debugging is enabled. While
/// disabled, it produces no os.log/console output and no file writes. The
/// call shape matches the os.Logger methods used in this codebase (`log`,
/// `log(level:)`, `debug`, `error`, `warning`, with optional `privacy:`), so
/// existing call sites keep working unchanged. Plain `Sendable`: all state
/// is immutable after init.
public final class SyncLogger: Sendable {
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
