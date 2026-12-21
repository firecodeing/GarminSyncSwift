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

public final class FileTransferHandler: MessageHandler {
    public var maxPacketSize = 375
    public let fetchUnknownFiles: Bool

    public private(set) var downloadedEvents: [FileDownloadedEvent] = []
    public private(set) var resumableDownload: FileFragment?

    /// The last fetch state of the legacy sync-start state machine, used for
    /// the "not relevant" guard on `SupportedFileTypesStatusMessage`
    /// (Android `previousFetchState`).
    public private(set) var previousFetchState: FileFetchState?

    /// Called when the legacy directory download completes: in new sync
    /// protocol mode the directory entries are ignored and the owner
    /// requests the V2 file list instead (Android `parseDirectoryEntries`).
    /// Also fired by a `FileAvailableMessage` carrying a directory entry.
    public var onDirectoryReceived: (() -> Void)?

    private let logger = Logger(subsystem: "com.garminsync.GarminSyncIos", category: "transfer")

    private var downloadFragment: FileFragment?
    private var uploadFragment: FileFragment?
    private var pendingUploads: [FileFragment] = []
    /// Follow-up messages beyond the first one produced by ``handle(_:)``,
    /// drained by the owner after the message handler chain runs.
    private var pendingFollowUps: [GFDIMessage] = []

    public init(fetchUnknownFiles: Bool = false) {
        self.fetchUnknownFiles = fetchUnknownFiles
    }

    /// The legacy sync-start fetch states (Android `FileFetchState`).
    public enum FileFetchState {
        /// GB initiates the download (phone or watch sync button).
        case gbPull
        /// The gadget sent a legacy sync request.
        case gfdiSynchronization
        case gfdiFilterStatus
        case gfdiSupportedFileTypesStatus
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

    // MARK: - MessageHandler conformance

    /// ``MessageHandler`` conformance: a non-throwing entry point that
    /// elaborates the message and returns the first follow-up message to
    /// send, if any. Additional follow-ups are queued in
    /// ``drainPendingFollowUps()``; elaboration errors are logged and produce
    /// no follow-up.
    @discardableResult
    public func handle(_ message: GFDIMessage) -> GFDIMessage? {
        guard let followups = try? elaborate(message) else {
            logger.error("handle: elaboration failed for \(String(describing: type(of: message)))")
            return nil
        }
        pendingFollowUps.append(contentsOf: followups.dropFirst())
        return followups.first
    }

    /// Returns and clears the additional follow-up messages queued by
    /// ``handle(_:)``.
    public func drainPendingFollowUps() -> [GFDIMessage] {
        let drained = pendingFollowUps
        pendingFollowUps = []
        return drained
    }

    // MARK: - Sync-start state machine

    /// Port of Android's `nextSyncStep`: advances the legacy sync-start state
    /// machine and returns the message to send next, if any. The
    /// legacy-flush toggle decision (request the V2 file list directly instead
    /// of running the filter sequence) is made by the caller, because wrapping
    /// the V2 request belongs to the protobuf layer.
    public func nextSyncStep(_ currentFetchState: FileFetchState) -> GFDIMessage? {
        switch currentFetchState {
        case .gbPull:
            previousFetchState = .gbPull
            // Fall through to the filter step, like Android's GB_PULL case
            // when the legacy sync flush is enabled.
            return filterStep()
        case .gfdiSynchronization:
            return filterStep()
        case .gfdiFilterStatus:
            previousFetchState = .gfdiFilterStatus
            return SupportedFileTypesMessage()
        case .gfdiSupportedFileTypesStatus:
            guard previousFetchState == .gfdiFilterStatus else {
                // The initial connection initialization also requests file
                // types: not relevant, nothing is sent.
                return nil
            }
            previousFetchState = .gfdiSupportedFileTypesStatus
            downloadFragment = FileFragment(directoryEntry: DirectoryEntry(
                fileIndex: 0,
                filetype: .directory,
                fileNumber: 0,
                specificFlags: 0,
                fileFlags: 0,
                fileSize: 0,
                fileDate: nil
            ))
            return DownloadRequestMessage(fileIndex: 0, dataSize: 0, requestType: .new)
        }
    }

    /// The filter step shared by the GB_PULL fall-through and the watch's
    /// synchronization message. Android defers the send via
    /// `runWhenUploadIdle`; iOS has no upload queue, so the filter message is
    /// returned directly.
    private func filterStep() -> GFDIMessage {
        previousFetchState = .gfdiSynchronization
        return FilterMessage(filterType: .onlyNew)
    }

    // MARK: - Elaboration

    @discardableResult
    public func elaborate(_ message: GFDIMessage) throws -> [GFDIMessage] {
        if let sync = message as? SynchronizationMessage {
            return sync.shouldProceed ? singular(nextSyncStep(.gfdiSynchronization)) : []
        }
        if message is FilterStatusMessage {
            return singular(nextSyncStep(.gfdiFilterStatus))
        }
        if message is SupportedFileTypesStatusMessage {
            return singular(nextSyncStep(.gfdiSupportedFileTypesStatus))
        }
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

    private func singular(_ message: GFDIMessage?) -> [GFDIMessage] {
        message.map { [$0] } ?? []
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
            // New sync protocol mode (the app's only mode): the directory
            // entries are ignored and the V2 file list is requested instead
            // (Android `parseDirectoryEntries`). No download event is
            // recorded for the directory itself.
            onDirectoryReceived?()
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

    private func conditionallyDownload(_ entry: DirectoryEntry) {
        guard !entry.isAllNull else { return }
        guard let filetype = entry.filetype else { return }
        guard filetype == .directory || filetype.pull || fetchUnknownFiles else { return }
        // New sync protocol mode: a directory entry triggers the V2 file list
        // request; every other entry is logged and ignored (Android's
        // `addFileToDownloadList`).
        if filetype == .directory {
            onDirectoryReceived?()
        } else {
            let typeDescription = String(describing: filetype)
            logger.warning(
                "Ignoring directory entry \(entry.fileIndex) of type \(typeDescription) in new sync protocol"
            )
        }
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
