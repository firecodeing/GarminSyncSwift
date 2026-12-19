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

public final class FileTransferHandler {
    public var maxPacketSize = 375
    public let fetchUnknownFiles: Bool

    public private(set) var pendingDownloads: [DirectoryEntry] = []
    public private(set) var downloadedEvents: [FileDownloadedEvent] = []
    public private(set) var lastDirectoryContainedFitFiles = false
    public private(set) var resumableDownload: FileFragment?

    private var downloadFragment: FileFragment?
    private var uploadFragment: FileFragment?
    private var pendingUploads: [FileFragment] = []

    public init(fetchUnknownFiles: Bool = false) {
        self.fetchUnknownFiles = fetchUnknownFiles
    }

    public var isDownloading: Bool {
        downloadFragment != nil
    }

    public var isUploading: Bool {
        uploadFragment != nil
    }

    public var isDownloadResumable: Bool {
        resumableDownload != nil
    }

    public func suspendDownload() {
        guard let fragment = downloadFragment else { return }
        resumableDownload = fragment
        downloadFragment = nil
    }

    public func discardResumableDownload() {
        resumableDownload = nil
    }

    public func resumeDownload() throws -> DownloadRequestMessage {
        guard let fragment = resumableDownload else {
            throw FileTransferError.notDownloading
        }
        resumableDownload = nil
        downloadFragment = fragment
        return DownloadRequestMessage(
            fileIndex: fragment.directoryEntry.fileIndex,
            dataSize: UInt32(fragment.dataSize),
            requestType: .continue,
            crcSeed: fragment.runningCrc,
            dataOffset: UInt32(fragment.data.count),
            requestFlags: 0
        )
    }

    public var isUploadIdle: Bool {
        uploadFragment == nil && pendingUploads.isEmpty
    }

    public func downloadDirectoryEntry(_ entry: DirectoryEntry) -> DownloadRequestMessage {
        downloadFragment = FileFragment(directoryEntry: entry)
        return DownloadRequestMessage(
            fileIndex: entry.fileIndex,
            dataSize: 0,
            requestType: .new
        )
    }

    public func initiateUpload(_ contents: [UInt8], filetype: GarminFileType) -> CreateFileMessage {
        startOrQueue(
            FileFragment(
                directoryEntry: DirectoryEntry(
                    fileIndex: 0,
                    filetype: filetype,
                    fileNumber: 0,
                    specificFlags: 0,
                    fileFlags: 0,
                    fileSize: UInt32(contents.count),
                    fileDate: nil
                ),
                contents: contents
            )
        )
    }

    @discardableResult
    public func handle(_ message: GFDIMessage) throws -> [GFDIMessage] {
        if let status = message as? DownloadRequestStatusMessage {
            return try processDownloadRequestStatus(status)
        }
        if let data = message as? FileTransferDataMessage {
            return try processDownloadChunk(data)
        }
        if let status = message as? CreateFileStatusMessage {
            return try processCreateFileStatus(status)
        }
        if let status = message as? UploadRequestStatusMessage {
            return try processUploadRequestStatus(status)
        }
        if let status = message as? FileTransferDataStatusMessage {
            return try processUploadProgress(status)
        }
        if let available = message as? FileAvailableMessage {
            conditionallyDownload(available.directoryEntry)
        }
        return []
    }

    private func processDownloadRequestStatus(_ status: DownloadRequestStatusMessage) throws -> [GFDIMessage] {
        guard let fragment = downloadFragment else {
            throw FileTransferError.notDownloading
        }
        guard status.canProceed else {
            downloadedEvents.append(
                FileDownloadedEvent(directoryEntry: fragment.directoryEntry, data: nil, success: false)
            )
            resumableDownload = fragment.data.isEmpty ? nil : fragment
            downloadFragment = nil
            return []
        }
        guard fragment.dataSize == 0 || fragment.dataSize == Int(status.maxFileSize) else {
            throw FileTransferError.sizeAlreadySet
        }
        if fragment.dataSize == 0 {
            var updated = fragment
            try updated.setSize(status.maxFileSize)
            downloadFragment = updated
        }
        return []
    }

    private func processDownloadChunk(_ message: FileTransferDataMessage) throws -> [GFDIMessage] {
        guard var fragment = downloadFragment else {
            throw FileTransferError.notDownloading
        }
        try fragment.append(message)
        if fragment.isComplete {
            try completeDownload(fragment)
            return []
        }
        downloadFragment = fragment
        return []
    }

    private func completeDownload(_ fragment: FileFragment) throws {
        if fragment.directoryEntry.filetype == .directory {
            try parseDirectoryEntries(fragment)
        } else {
            downloadedEvents.append(
                FileDownloadedEvent(
                    directoryEntry: fragment.directoryEntry,
                    data: fragment.data,
                    success: true
                )
            )
        }
        downloadFragment = nil
    }

    private func parseDirectoryEntries(_ fragment: FileFragment) throws {
        guard fragment.data.count % 16 == 0 else {
            throw FileTransferError.invalidDirectoryLength(fragment.data.count)
        }
        var reader = MessageReader(fragment.data)
        var hasFitFiles = false
        while reader.remaining > 0 {
            let entry = try DirectoryEntry.parse(&reader)
            hasFitFiles = hasFitFiles || (entry.filetype?.isFitFile ?? false)
            conditionallyDownload(entry)
        }
        lastDirectoryContainedFitFiles = hasFitFiles
        downloadedEvents.append(
            FileDownloadedEvent(directoryEntry: fragment.directoryEntry, data: fragment.data, success: true)
        )
    }

    private func conditionallyDownload(_ entry: DirectoryEntry) {
        guard !entry.isAllNull else { return }
        guard let filetype = entry.filetype else { return }
        guard filetype == .directory || filetype.pull || fetchUnknownFiles else { return }
        pendingDownloads.append(entry)
    }

    private func startOrQueue(_ fragment: FileFragment) -> CreateFileMessage {
        if let current = uploadFragment {
            pendingUploads.append(fragment)
            return CreateFileMessage(
                fileSize: UInt32(fragment.dataSize),
                filetype: current.directoryEntry.filetype,
                sendOutgoing: false
            )
        }
        return startUpload(fragment)
    }

    private func startUpload(_ fragment: FileFragment) -> CreateFileMessage {
        uploadFragment = fragment
        return CreateFileMessage(
            fileSize: UInt32(fragment.dataSize),
            filetype: fragment.directoryEntry.filetype
        )
    }

    private func advanceQueue(_ success: Bool) -> [GFDIMessage] {
        uploadFragment = nil
        guard !pendingUploads.isEmpty else { return [] }
        let next = pendingUploads.removeFirst()
        return [startUpload(next)]
    }

    private func processCreateFileStatus(_ status: CreateFileStatusMessage) throws -> [GFDIMessage] {
        guard status.canProceed else {
            return advanceQueue(false)
        }
        guard let fragment = uploadFragment else {
            throw FileTransferError.notUploading
        }
        let uploadRequest = UploadRequestMessage(fileIndex: status.fileIndex, size: UInt32(fragment.dataSize))
        return [uploadRequest]
    }

    private func processUploadRequestStatus(_ status: UploadRequestStatusMessage) throws -> [GFDIMessage] {
        guard var fragment = uploadFragment else {
            throw FileTransferError.notUploading
        }
        guard status.canProceed else {
            return advanceQueue(false)
        }
        guard status.dataOffset == fragment.nextDataOffset else {
            throw FileTransferError.unalignedUploadOffset(
                expected: fragment.nextDataOffset,
                actual: status.dataOffset
            )
        }
        let chunk = fragment.take(maxPacketSize: maxPacketSize)
        uploadFragment = fragment
        return [chunk]
    }

    private func processUploadProgress(_ status: FileTransferDataStatusMessage) throws -> [GFDIMessage] {
        guard var fragment = uploadFragment else {
            throw FileTransferError.notUploading
        }
        if UInt32(fragment.dataSize) <= status.dataOffset {
            return advanceQueue(true) + [SystemEventMessage(eventType: .syncComplete, value: nil)]
        }
        guard status.canProceed else {
            return advanceQueue(false)
        }
        guard status.dataOffset == fragment.nextDataOffset else {
            throw FileTransferError.unalignedUploadOffset(
                expected: fragment.nextDataOffset,
                actual: status.dataOffset
            )
        }
        let chunk = fragment.take(maxPacketSize: maxPacketSize)
        uploadFragment = fragment
        return [chunk]
    }
}
