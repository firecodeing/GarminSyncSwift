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

public struct FileFragment: Sendable {
    /// Upper bound on accepted download sizes (100 MiB). Garmin files (FIT activities,
    /// firmware, directory listings) are orders of magnitude smaller; anything larger
    /// indicates a malicious or compromised peripheral.
    private static let maxAcceptableFileSize: UInt32 = 100 * 1024 * 1024

    public let directoryEntry: DirectoryEntry
    public private(set) var dataSize: Int
    private var receivedData: [UInt8]
    private var uploadData: [UInt8]
    private var uploadPosition: Int
    public private(set) var runningCrc: UInt16

    init(directoryEntry: DirectoryEntry) {
        self.directoryEntry = directoryEntry
        dataSize = 0
        receivedData = []
        uploadData = []
        uploadPosition = 0
        runningCrc = 0
    }

    init(directoryEntry: DirectoryEntry, contents: [UInt8]) {
        self.directoryEntry = directoryEntry
        dataSize = contents.count
        receivedData = []
        uploadData = contents
        uploadPosition = 0
        runningCrc = 0
    }

    public var isComplete: Bool {
        dataSize > 0 && receivedData.count >= dataSize
    }

    public var data: [UInt8] {
        receivedData
    }

    public var nextDataOffset: UInt32 {
        UInt32(uploadPosition)
    }

    mutating func setSize(_ maxFileSize: UInt32) throws {
        guard dataSize == 0 else {
            throw FileTransferError.sizeAlreadySet
        }
        guard maxFileSize <= Self.maxAcceptableFileSize else {
            throw FileTransferError.fileSizeTooLarge(maxFileSize)
        }
        dataSize = Int(maxFileSize)
        receivedData = []
        receivedData.reserveCapacity(dataSize)
    }

    mutating func append(_ message: FileTransferDataMessage) throws {
        guard UInt32(receivedData.count) == message.dataOffset else {
            throw FileTransferError.offsetMismatch(
                expected: UInt32(receivedData.count),
                actual: message.dataOffset
            )
        }
        let dataCrc = ChecksumCalculator.computeCrc(runningCrc, message.payload)
        guard message.crc == dataCrc else {
            throw FileTransferError.crcMismatch(expected: dataCrc, actual: message.crc)
        }
        runningCrc = dataCrc
        receivedData.append(contentsOf: message.payload)
    }

    mutating func take(maxPacketSize: Int) -> FileTransferDataMessage {
        let payloadLength = min(uploadData.count - uploadPosition, max(0, maxPacketSize - 13))
        let chunk = Array(uploadData[uploadPosition..<(uploadPosition + payloadLength)])
        let currentOffset = uploadPosition
        uploadPosition += payloadLength
        runningCrc = ChecksumCalculator.computeCrc(runningCrc, chunk)
        return FileTransferDataMessage(
            payload: chunk,
            dataOffset: UInt32(currentOffset),
            crc: runningCrc
        )
    }
}
