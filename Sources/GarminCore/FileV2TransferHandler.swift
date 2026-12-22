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

import OSLog

public final class FileV2TransferHandler: CommunicatorServiceCallback {
    /// Upper bound on accumulated transfer bytes (100 MiB), matching the limit
    /// FileFragment enforces for GFDI downloads. Legitimate Garmin files are
    /// orders of magnitude smaller and arrive zlib-compressed here, hence
    /// smaller still; exceeding the cap indicates a malicious or compromised
    /// peripheral streaming data without bound. Kept as the documented FLAG-5
    /// deviation: Android's V2 path has no caps.
    private static let maxBufferedDataSize = 100 * 1024 * 1024

    private let logger = Logger(subsystem: "com.garminsync.GarminSyncIos", category: "transfer")

    /// Transfer slot allocated by the pull item response. Nil until the watch
    /// answers the pull request: the service is registered first so the watch
    /// finds a live transport when it allocates the slot.
    public private(set) var transferHandle: UInt32?
    public private(set) var receivedData: [UInt8] = []
    public private(set) var didStart = false
    public private(set) var completedFiles: [FileV2DownloadedData] = []
    /// Whether the watch accepted the transfer service registration.
    public private(set) var isConnected = false
    /// Called when the transfer service closes and the file data is ready.
    /// A terminal result recorded before this closure was set (a synchronous
    /// close during init) is delivered as soon as it is assigned.
    public var onComplete: ((FileV2DownloadedData) -> Void)? {
        didSet {
            guard let onComplete, let result = pendingResult else { return }
            pendingResult = nil
            onComplete(result)
        }
    }

    /// Called after each chunk arrives, with the total bytes received so far.
    public var onProgress: ((Int) -> Void)?
    /// Called when the service registration completes, so the owner sends the
    /// pull request without waiting for the next GFDI packet.
    public var onConnected: (() -> Void)?

    private let communicator: CommunicatorV2
    private var writer: ServiceWriter?
    private var didRequestFile = false
    private var didOverflow = false
    /// Whether the first transfer message has been validated (T1).
    private var didValidateFirstMessage = false
    /// Whether a terminal result was already recorded: every transfer
    /// produces at most one.
    private var didTerminate = false
    /// Terminal result recorded while `onComplete` was still nil.
    private var pendingResult: FileV2DownloadedData?

    public init(communicator: CommunicatorV2) {
        self.communicator = communicator
    }

    /// Registers the transfer service. Called after the owner wires its
    /// callbacks: with no free service the registration fails synchronously
    /// and the item has to report that failure to an attached callback.
    public func start() {
        logger.log(level: .default, "start: registering file transfer service")
        communicator.startTransfer(self)
    }

    public func onConnect(_ writer: ServiceWriter) {
        self.writer = writer
        isConnected = true
        didStart = true
        logger.log(level: .default, "onConnect: transfer service ready (handle \(self.handleDescription))")
        onConnected?()
        requestFileIfPossible()
    }

    /// Attaches the transfer handle from the pull item response and, when the
    /// service is already up, starts the data transfer immediately.
    public func beginTransfer(handle: UInt32) {
        transferHandle = handle
        logger.log(
            level: .default,
            "beginTransfer: handle \(handle) attached (connected=\(self.isConnected))"
        )
        requestFileIfPossible()
    }

    /// Fails the transfer before any data arrives and closes the transfer
    /// service, so the next item starts from a clean slot.
    public func abort(reason: String) {
        logger.log(level: .error, "abort: \(reason); closing the transfer service")
        writer?.close()
        terminate(with: FileV2DownloadedData(transferHandle: transferHandle ?? 0, data: [], success: false))
    }

    public func onMessage(_ value: [UInt8]) {
        let preview = value.prefix(16).map { String(format: "%02x", $0) }.joined(separator: " ")
        logger.log(level: .default, "onMessage: handle \(self.handleDescription) chunk \(value.count) bytes \(preview)")
        guard !didOverflow, !didTerminate else { return }
        if !didValidateFirstMessage {
            // T1: the first message on a transfer service must start with
            // 00 00 00; it is skipped and not buffered into the payload.
            // Anything else aborts the transfer with a failed result, like
            // Android's "Got unexpected first message" clearing the current
            // item.
            guard value.count >= 3, value[0] == 0x00, value[1] == 0x00, value[2] == 0x00 else {
                logger.error("onMessage: \(self.handleDescription) got unexpected first message")
                terminate(with: FileV2DownloadedData(transferHandle: transferHandle ?? 0, data: [], success: false))
                return
            }
            didValidateFirstMessage = true
            return
        }
        guard receivedData.count + value.count <= Self.maxBufferedDataSize else {
            receivedData = []
            didOverflow = true
            return
        }
        receivedData.append(contentsOf: value)
        onProgress?(receivedData.count)
    }

    public func onClose() {
        let closeSummary = "didStart=\(didStart) bytes=\(receivedData.count) overflow=\(didOverflow)"
        logger.log(level: .default, "onClose: handle \(self.handleDescription) \(closeSummary)")
        guard !didOverflow else {
            logger.log(level: .error, "onClose: \(self.handleDescription) overflowed")
            terminate(with: FileV2DownloadedData(transferHandle: transferHandle ?? 0, data: [], success: false))
            return
        }
        guard !receivedData.isEmpty else {
            // A zero-byte close means the watch never streamed anything: the
            // item fails so the queue moves on to the next one instead of
            // leaving the transfer slot occupied for the rest of the session.
            logger.warning(
                "onClose: \(self.handleDescription) closed with zero buffered bytes; failing the item"
            )
            terminate(with: FileV2DownloadedData(transferHandle: transferHandle ?? 0, data: [], success: false))
            return
        }
        guard let inflated = ZlibInflator.inflate(receivedData) else {
            logger.log(
                level: .error,
                "onClose: \(self.handleDescription) inflate failed (\(self.receivedData.count) bytes)"
            )
            terminate(with: FileV2DownloadedData(transferHandle: transferHandle ?? 0, data: [], success: false))
            return
        }
        guard !inflated.isEmpty else {
            logger.log(level: .error, "onClose: \(self.handleDescription) inflated to zero bytes")
            terminate(with: FileV2DownloadedData(transferHandle: transferHandle ?? 0, data: [], success: false))
            return
        }
        logger.log(level: .default, "onClose: \(self.handleDescription) succeeded (\(inflated.count) bytes)")
        terminate(with: FileV2DownloadedData(transferHandle: transferHandle ?? 0, data: inflated, success: true))
    }

    public func onRegistrationFailed(status: UInt8) {
        // The watch rejected the registration, so no data will ever arrive:
        // terminate with the same failed result an aborted transfer yields.
        // This path and `onClose` are mutually exclusive (a parked callback
        // is unparked on the registration response), so the handler still
        // produces at most one terminal result.
        logger.log(level: .error, "onRegistrationFailed: status \(status)")
        terminate(with: FileV2DownloadedData(transferHandle: transferHandle ?? 0, data: [], success: false))
    }

    private var handleDescription: String {
        transferHandle.map(String.init) ?? "unpaired"
    }

    /// Writes the 6-byte "request file" message once both the transfer
    /// handle and the service registration are known.
    private func requestFileIfPossible() {
        guard isConnected, !didRequestFile, let writer, let transferHandle else { return }
        didRequestFile = true
        var request: [UInt8] = [0x00, 0x00]
        request.append(UInt8(truncatingIfNeeded: transferHandle))
        request.append(UInt8(truncatingIfNeeded: transferHandle >> 8))
        request.append(0x00)
        request.append(0x00)
        let description = request.map { String(format: "%02x", $0) }.joined(separator: " ")
        logger.log(level: .default, "requestFile: handle \(transferHandle) request \(description)")
        writer.write(request)
    }

    /// Records the single terminal result and delivers it, either right away
    /// or later when the owner attaches `onComplete`.
    private func terminate(with result: FileV2DownloadedData) {
        guard !didTerminate else { return }
        didTerminate = true
        completedFiles.append(result)
        if let onComplete {
            onComplete(result)
        } else {
            pendingResult = result
        }
    }
}
