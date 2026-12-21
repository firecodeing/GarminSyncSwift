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
    /// peripheral streaming data without bound.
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
        guard !didOverflow else { return }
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
        // Every close terminates the transfer with exactly one result: a
        // zero-byte close (started or never started) yields a failed file
        // instead of returning silently, so the owner always hears back.
        guard !didOverflow else {
            logger.log(level: .error, "onClose: \(self.transferHandle) overflowed")
            terminate(with: FileV2DownloadedData(transferHandle: transferHandle, data: [], success: false))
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
            logger.log(level: .default, "onClose: \(self.transferHandle) closed with zero bytes")
            terminate(with: FileV2DownloadedData(transferHandle: transferHandle, data: [], success: false))
            return
        }
        logger.log(level: .default, "onClose: \(self.transferHandle) succeeded (\(inflated.count) bytes)")
        terminate(with: FileV2DownloadedData(transferHandle: transferHandle, data: inflated, success: true))
    }

    public func onRegistrationFailed(status: UInt8) {
        // The watch rejected the registration, so no data will ever arrive:
        // terminate with the same failed result a zero-byte close yields.
        // This path and `onClose` are mutually exclusive (a parked callback
        // is unparked on the registration response), so the handler still
        // produces exactly one terminal result.
        logger.log(level: .error, "onRegistrationFailed: \(self.transferHandle) status \(status)")
        terminate(with: FileV2DownloadedData(transferHandle: transferHandle, data: [], success: false))
    }

    /// Records the single terminal result and delivers it, either right away
    /// or later when the owner attaches `onComplete`.
    private func terminate(with result: FileV2DownloadedData) {
        completedFiles.append(result)
        if let onComplete {
            onComplete(result)
        } else {
            pendingResult = result
        }
    }
}
