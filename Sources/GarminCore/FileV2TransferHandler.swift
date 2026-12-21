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

public final class FileV2TransferHandler: CommunicatorServiceCallback {
    /// Upper bound on accumulated transfer bytes (100 MiB), matching the limit
    /// FileFragment enforces for GFDI downloads. Legitimate Garmin files are
    /// orders of magnitude smaller and arrive zlib-compressed here, hence
    /// smaller still; exceeding the cap indicates a malicious or compromised
    /// peripheral streaming data without bound.
    private static let maxBufferedDataSize = 100 * 1024 * 1024

    public let transferHandle: UInt32
    public private(set) var receivedData: [UInt8] = []
    public private(set) var didStart = false
    public private(set) var completedFiles: [FileV2DownloadedData] = []
    /// Called when the transfer service closes and the file data is ready.
    public var onComplete: ((FileV2DownloadedData) -> Void)?
    /// Called after each chunk arrives, with the total bytes received so far.
    public var onProgress: ((Int) -> Void)?

    private let communicator: CommunicatorV2
    private var didOverflow = false

    public init(communicator: CommunicatorV2, transferHandle: UInt32) {
        self.communicator = communicator
        self.transferHandle = transferHandle
        communicator.startTransfer(self)
    }

    public func onConnect(_ writer: ServiceWriter) {
        didStart = true
        var request: [UInt8] = [0x00, 0x00]
        request.append(UInt8(truncatingIfNeeded: transferHandle))
        request.append(UInt8(truncatingIfNeeded: transferHandle >> 8))
        request.append(0x00)
        request.append(0x00)
        writer.write(request)
    }

    public func onMessage(_ value: [UInt8]) {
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
        // Every close terminates the transfer with exactly one result: a
        // zero-byte close (started or never started) yields a failed file
        // instead of returning silently, so the owner always hears back.
        guard !didOverflow, let inflated = ZlibInflator.inflate(receivedData), !inflated.isEmpty else {
            let result = FileV2DownloadedData(transferHandle: transferHandle, data: [], success: false)
            completedFiles.append(result)
            onComplete?(result)
            return
        }
        let result = FileV2DownloadedData(transferHandle: transferHandle, data: inflated, success: true)
        completedFiles.append(result)
        onComplete?(result)
    }
}
