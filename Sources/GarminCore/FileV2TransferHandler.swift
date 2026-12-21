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

    public let transferHandle: UInt32
    public private(set) var receivedData: [UInt8] = []
    public private(set) var didStart = false
    public private(set) var completedFiles: [FileV2DownloadedData] = []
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

    private let communicator: CommunicatorV2
    private var didOverflow = false
    /// Whether the first transfer message has been validated (T1).
    private var didValidateFirstMessage = false
    /// Whether a terminal result was already recorded: every transfer
    /// produces at most one.
    private var didTerminate = false
    /// Terminal result recorded while `onComplete` was still nil.
    private var pendingResult: FileV2DownloadedData?

    public init(communicator: CommunicatorV2, transferHandle: UInt32) {
        self.communicator = communicator
        self.transferHandle = transferHandle
        logger.log(level: .default, "init: startTransfer for handle \(self.transferHandle)")
        communicator.startTransfer(self)
    }

    public func onConnect(_ writer: ServiceWriter) {
        didStart = true
        var request: [UInt8] = [0x00, 0x00]
        request.append(UInt8(truncatingIfNeeded: transferHandle))
        request.append(UInt8(truncatingIfNeeded: transferHandle >> 8))
        request.append(0x00)
        request.append(0x00)
        let requestDescription = request.map { String(format: "%02x", $0) }.joined(separator: " ")
        logger.log(level: .default, "onConnect: handle \(self.transferHandle) connected, request \(requestDescription)")
        writer.write(request)
    }

    public func onMessage(_ value: [UInt8]) {
        let preview = value.prefix(16).map { String(format: "%02x", $0) }.joined(separator: " ")
        logger.log(level: .default, "onMessage: handle \(self.transferHandle) chunk \(value.count) bytes \(preview)")
        guard !didOverflow, !didTerminate else { return }
        if !didValidateFirstMessage {
            // T1: the first message on a transfer service must start with
            // 00 00 00; it is skipped and not buffered into the payload.
            // Anything else aborts the transfer with a failed result, like
            // Android's "Got unexpected first message" clearing the current
            // item.
            guard value.count >= 3, value[0] == 0x00, value[1] == 0x00, value[2] == 0x00 else {
                logger.error("onMessage: \(self.transferHandle) got unexpected first message")
                terminate(with: FileV2DownloadedData(transferHandle: transferHandle, data: [], success: false))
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
        logger.log(level: .default, "onClose: handle \(self.transferHandle) \(closeSummary)")
        guard !didOverflow else {
            logger.log(level: .error, "onClose: \(self.transferHandle) overflowed")
            terminate(with: FileV2DownloadedData(transferHandle: transferHandle, data: [], success: false))
            return
        }
        guard !receivedData.isEmpty else {
            // FLAG-1 (replicated): a zero-byte close produces no terminal
            // result — the transfer slot stays occupied and the queue stalls
            // until disconnect/reconnect resets the state (Android: "File
            // transfer closed with 0 bytes in the buffer" returns early
            // without clearing the current item).
            logger.warning(
                "onClose: \(self.transferHandle) closed with zero buffered bytes; leaving the transfer slot occupied"
            )
            return
        }
        guard let inflated = ZlibInflator.inflate(receivedData) else {
            logger.log(
                level: .error,
                "onClose: \(self.transferHandle) inflate failed (\(self.receivedData.count) bytes)"
            )
            terminate(with: FileV2DownloadedData(transferHandle: transferHandle, data: [], success: false))
            return
        }
        guard !inflated.isEmpty else {
            logger.log(level: .error, "onClose: \(self.transferHandle) inflated to zero bytes")
            terminate(with: FileV2DownloadedData(transferHandle: transferHandle, data: [], success: false))
            return
        }
        logger.log(level: .default, "onClose: \(self.transferHandle) succeeded (\(inflated.count) bytes)")
        terminate(with: FileV2DownloadedData(transferHandle: transferHandle, data: inflated, success: true))
    }

    public func onRegistrationFailed(status: UInt8) {
        // The watch rejected the registration, so no data will ever arrive:
        // terminate with the same failed result an aborted transfer yields.
        // This path and `onClose` are mutually exclusive (a parked callback
        // is unparked on the registration response), so the handler still
        // produces at most one terminal result.
        logger.log(level: .error, "onRegistrationFailed: \(self.transferHandle) status \(status)")
        terminate(with: FileV2DownloadedData(transferHandle: transferHandle, data: [], success: false))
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
