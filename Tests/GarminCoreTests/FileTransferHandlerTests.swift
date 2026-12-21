/*  Copyright (C) 2024-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Foundation
import Testing
@testable import GarminCore

@Suite("File transfer handler")
struct FileTransferHandlerTests {
    // MARK: - Legacy sync-start state machine (B4)

    @Test
    func legacySyncStartSequenceRunsFilterToDirectoryRequest() throws {
        let handler = FileTransferHandler()

        // GB_PULL with the legacy flush enabled: the filter step is returned.
        let filter = try #require(handler.nextSyncStep(.gbPull) as? FilterMessage)
        #expect(filter.filterType == .onlyNew)
        #expect(handler.previousFetchState == .gfdiSynchronization)

        // FilterStatusMessage: the supported file types request follows.
        let supportedTypes = try #require(
            try handler.elaborate(FilterStatusMessage(originalMessage: .filter, status: .ack, unk: 0)).first
                as? SupportedFileTypesMessage
        )
        #expect(supportedTypes.garminMessage == .supportedFileTypesRequest)
        #expect(handler.previousFetchState == .gfdiFilterStatus)

        // SupportedFileTypesStatusMessage after the filter status: the
        // directory download request follows.
        let download = try #require(
            try handler.elaborate(
                SupportedFileTypesStatusMessage(
                    originalMessage: .supportedFileTypesRequest,
                    status: .ack,
                    fileTypes: []
                )
            ).first as? DownloadRequestMessage
        )
        #expect(download.fileIndex == 0)
        #expect(download.dataSize == 0)
        #expect(download.requestType == .new)
        #expect(download.crcSeed == 0)
        #expect(download.dataOffset == 0)
        #expect(download.requestFlags == 0)
        #expect(handler.isDownloading)
        #expect(handler.previousFetchState == .gfdiSupportedFileTypesStatus)
    }

    @Test
    func supportedFileTypesStatusWithoutFilterStatusIsNotRelevant() throws {
        let handler = FileTransferHandler()

        // No preceding filter status (for example the GFDI-ready
        // initialization also requests file types): nothing is sent.
        let replies = try handler.elaborate(
            SupportedFileTypesStatusMessage(originalMessage: .supportedFileTypesRequest, status: .ack, fileTypes: [])
        )

        #expect(replies.isEmpty)
        #expect(!handler.isDownloading)
    }

    @Test
    func filterStatusNonAckStillAdvancesToSupportedFileTypes() throws {
        let handler = FileTransferHandler()
        _ = handler.nextSyncStep(.gbPull)

        // The official client continues to the next step on a non-ACK status
        // (compatibility fix).
        let supportedTypes = try #require(
            try handler.elaborate(FilterStatusMessage(originalMessage: .filter, status: .nak, unk: 1)).first
                as? SupportedFileTypesMessage
        )
        #expect(supportedTypes.garminMessage == .supportedFileTypesRequest)
    }

    @Test
    func synchronizationMessageWithProceedSendsFilter() throws {
        let handler = FileTransferHandler()
        let sync = SynchronizationMessage(synchronizationType: .manual, syncBitmask: 0)

        let followup = try #require(try handler.elaborate(sync).first as? FilterMessage)

        #expect(followup.filterType == .onlyNew)
        #expect(handler.previousFetchState == .gfdiSynchronization)
    }

    @Test
    func synchronizationMessageWithoutProceedSendsNothing() throws {
        let handler = FileTransferHandler()
        // shouldProceed is false: the type is not manual and no proceed bit is set.
        let sync = SynchronizationMessage(synchronizationType: .automatic, syncBitmask: 0)

        #expect(try handler.elaborate(sync).isEmpty)
    }

    // MARK: - Directory download in new sync protocol mode (B4)

    @Test
    func directoryDownloadCompleteRequestsV2FileList() throws {
        let handler = FileTransferHandler()
        var directoryReceived = false
        handler.onDirectoryReceived = { directoryReceived = true }

        _ = handler.downloadDirectoryEntry(makeEntry(fileIndex: 0, filetype: .directory))
        _ = try handler.elaborate(makeDownloadStatus(ack: true, maxFileSize: 32))

        let data = makeDirectoryData([
            makeEntry(fileIndex: 0x10, filetype: .settings, fileSize: 64),
            makeEntry(fileIndex: 0x11, filetype: .activity, fileSize: 4096, timestamp: 1_700_000_000),
        ])
        try deliverDownload(handler, data: data)

        // In new sync protocol mode the directory entries are ignored and the
        // V2 file list is requested; no download event is recorded for the
        // directory itself.
        #expect(directoryReceived)
        #expect(handler.downloadedEvents.isEmpty)
        #expect(!handler.isDownloading)
    }

    @Test
    func fileAvailableDirectoryEntryRequestsV2FileList() throws {
        let handler = FileTransferHandler()
        var directoryReceived = false
        handler.onDirectoryReceived = { directoryReceived = true }

        let message = try #require(try GFDIParser
            .parseIncoming(fileAvailablePacket(filetype: .directory)) as? FileAvailableMessage)
        _ = handler.handle(message)

        #expect(directoryReceived)
    }

    @Test
    func fileAvailableNonDirectoryEntryIsIgnoredInNewSyncProtocol() throws {
        let handler = FileTransferHandler()
        var directoryReceived = false
        handler.onDirectoryReceived = { directoryReceived = true }

        // A pullable activity entry is logged and ignored: in new sync
        // protocol mode only directory entries trigger the V2 file list.
        let message = try #require(try GFDIParser
            .parseIncoming(fileAvailablePacket(filetype: .activity)) as? FileAvailableMessage)
        _ = handler.handle(message)

        #expect(!directoryReceived)
        #expect(handler.downloadedEvents.isEmpty)
    }

    // MARK: - Downloads

    @Test
    func downloadAccumulatesChunksAndCompletes() throws {
        let handler = FileTransferHandler()
        let entry = makeEntry(fileIndex: 0x10, filetype: .activity, fileSize: 4096)
        _ = handler.downloadDirectoryEntry(entry)
        _ = try handler.elaborate(makeDownloadStatus(ack: true, maxFileSize: 8))

        let first = [UInt8](1...5)
        let second = [UInt8](6...8)
        _ = try handler.elaborate(FileTransferDataMessage(
            payload: first,
            dataOffset: 0,
            crc: ChecksumCalculator.computeCrc(0, first),
            sendOutgoing: false
        ))
        #expect(handler.isDownloading)

        try handler.elaborate(FileTransferDataMessage(
            payload: second,
            dataOffset: 5,
            crc: ChecksumCalculator.computeCrc(ChecksumCalculator.computeCrc(0, first), second),
            sendOutgoing: false
        ))

        #expect(!handler.isDownloading)
        #expect(handler.downloadedEvents.count == 1)
        let event = handler.downloadedEvents.first
        #expect(event?.success == true)
        #expect(event?.data == first + second)
        #expect(event?.directoryEntry.fileIndex == 0x10)
    }

    @Test
    func downloadFailureSignalsEventWithoutData() throws {
        let handler = FileTransferHandler()
        _ = handler.downloadDirectoryEntry(makeEntry(fileIndex: 0x10, filetype: .activity))
        _ = try handler.elaborate(makeDownloadStatus(ack: false, maxFileSize: 0))

        #expect(!handler.isDownloading)
        #expect(handler.downloadedEvents.count == 1)
        #expect(handler.downloadedEvents.first?.success == false)
        #expect(handler.downloadedEvents.first?.data == nil)
    }

    @Test
    func downloadRejectsCrcMismatch() throws {
        let handler = FileTransferHandler()
        _ = handler.downloadDirectoryEntry(makeEntry(fileIndex: 0x10, filetype: .activity))
        _ = try handler.elaborate(makeDownloadStatus(ack: true, maxFileSize: 4))

        let payload = [UInt8](1...4)
        let expectedCrc = ChecksumCalculator.computeCrc(0, payload)
        #expect(throws: FileTransferError.crcMismatch(expected: expectedCrc, actual: expectedCrc ^ 0xFFFF)) {
            try handler.elaborate(FileTransferDataMessage(
                payload: payload,
                dataOffset: 0,
                crc: expectedCrc ^ 0xFFFF,
                sendOutgoing: false
            ))
        }
    }

    @Test
    func downloadRejectsDuplicateOffset() throws {
        let handler = FileTransferHandler()
        _ = handler.downloadDirectoryEntry(makeEntry(fileIndex: 0x10, filetype: .activity))
        _ = try handler.elaborate(makeDownloadStatus(ack: true, maxFileSize: 8))

        let payload = [UInt8](1...4)
        _ = try handler.elaborate(FileTransferDataMessage(
            payload: payload,
            dataOffset: 0,
            crc: ChecksumCalculator.computeCrc(0, payload),
            sendOutgoing: false
        ))

        #expect(throws: FileTransferError.offsetMismatch(expected: 4, actual: 0)) {
            try handler.elaborate(FileTransferDataMessage(
                payload: payload,
                dataOffset: 0,
                crc: ChecksumCalculator.computeCrc(ChecksumCalculator.computeCrc(0, payload), payload),
                sendOutgoing: false
            ))
        }
    }

    @Test
    func downloadWithoutActiveFragmentThrows() {
        let handler = FileTransferHandler()
        #expect(throws: FileTransferError.notDownloading) {
            try handler.elaborate(makeDownloadStatus(ack: true, maxFileSize: 4))
        }
    }

    @Test
    func downloadRejectsOversizedMaxFileSize() throws {
        let handler = FileTransferHandler()
        _ = handler.downloadDirectoryEntry(makeEntry(fileIndex: 0x10, filetype: .activity))
        #expect(throws: FileTransferError.fileSizeTooLarge(0xFFFFFFFF)) {
            try handler.elaborate(makeDownloadStatus(ack: true, maxFileSize: 0xFFFFFFFF))
        }
        #expect(handler.isDownloading)
    }

    // MARK: - MessageHandler conformance

    @Test
    func handleReturnsFirstFollowUpAndQueuesTheRest() throws {
        let handler = FileTransferHandler()
        _ = handler.initiateUpload((0..<400).map { UInt8(truncatingIfNeeded: $0) }, filetype: .activity)
        _ = handler.initiateUpload([0x01, 0x02], filetype: .settings)
        _ = try handler.elaborate(makeCreateFileStatus(fileIndex: 7))
        _ = try handler.elaborate(makeUploadRequestStatus(dataOffset: 0))
        _ = try handler.elaborate(makeTransferDataStatus(dataOffset: 362))

        // The upload completes with a queued next file plus the sync-complete
        // event: the chain gets the first, the owner drains the rest.
        let first = handler.handle(makeTransferDataStatus(dataOffset: 400))
        #expect(first is CreateFileMessage)
        let rest = handler.drainPendingFollowUps()
        #expect(rest.count == 1)
        #expect(rest.first is SystemEventMessage)
        #expect(handler.drainPendingFollowUps().isEmpty)
    }

    @Test
    func handleLogsElaborationErrorsWithoutThrowing() {
        let handler = FileTransferHandler()

        // No active download: the throwing machinery would raise
        // notDownloading; the non-throwing entry point produces no follow-up.
        #expect(handler.handle(makeDownloadStatus(ack: true, maxFileSize: 4)) == nil)
    }

    // MARK: - Uploads

    @Test
    func uploadFlowSendsChunksUntilSyncComplete() throws {
        let handler = FileTransferHandler()
        let contents = (0..<400).map { UInt8(truncatingIfNeeded: $0) }
        let create = handler.initiateUpload(contents, filetype: .activity)
        #expect(create.fileSize == 400)
        #expect(create.outgoingMessage != nil)
        #expect(handler.isUploading)

        let uploadRequest = try #require(
            try handler.elaborate(makeCreateFileStatus(fileIndex: 7)).first as? UploadRequestMessage
        )
        #expect(uploadRequest.fileIndex == 7)
        #expect(uploadRequest.size == 400)

        let chunk = try #require(
            try handler.elaborate(makeUploadRequestStatus(dataOffset: 0)).first as? FileTransferDataMessage
        )
        let firstPayload = Array(contents[0..<362])
        #expect(chunk.payload == firstPayload)
        #expect(chunk.dataOffset == 0)
        #expect(chunk.crc == ChecksumCalculator.computeCrc(0, firstPayload))

        let chunk2 = try #require(
            try handler.elaborate(makeTransferDataStatus(dataOffset: 362)).first as? FileTransferDataMessage
        )
        let secondPayload = Array(contents[362..<400])
        #expect(chunk2.payload == secondPayload)
        #expect(chunk2.dataOffset == 362)
        #expect(chunk2.crc == ChecksumCalculator.computeCrc(chunk.crc, secondPayload))

        let completion = try handler.elaborate(makeTransferDataStatus(dataOffset: 400))
        #expect(completion.count == 1)
        let systemEvent = try #require(completion.first as? SystemEventMessage)
        #expect(systemEvent.eventType == .syncComplete)
        #expect(handler.isUploadIdle)
    }

    @Test
    func uploadQueuesSecondFileUntilFirstCompletes() throws {
        let handler = FileTransferHandler()
        let first = (0..<400).map { UInt8(truncatingIfNeeded: $0) }
        let second = [UInt8](0..<10)
        _ = handler.initiateUpload(first, filetype: .activity)
        let queuedCreate = handler.initiateUpload(second, filetype: .settings)
        #expect(queuedCreate.outgoingMessage == nil)

        _ = try handler.elaborate(makeCreateFileStatus(fileIndex: 7))
        _ = try handler.elaborate(makeUploadRequestStatus(dataOffset: 0))
        _ = try handler.elaborate(makeTransferDataStatus(dataOffset: 362))
        let completion = try handler.elaborate(makeTransferDataStatus(dataOffset: 400))

        #expect(completion.count == 2)
        let nextCreate = try #require(completion.first as? CreateFileMessage)
        #expect(nextCreate.fileSize == 10)
        #expect(nextCreate.filetype == .settings)
        #expect(nextCreate.outgoingMessage != nil)
        #expect(completion.last is SystemEventMessage)
        #expect(handler.isUploading)

        let uploadRequest = try #require(
            try handler.elaborate(makeCreateFileStatus(fileIndex: 8)).first as? UploadRequestMessage
        )
        #expect(uploadRequest.fileIndex == 8)
        #expect(uploadRequest.size == 10)
    }

    @Test
    func uploadFailureAdvancesToQueuedFile() throws {
        let handler = FileTransferHandler()
        _ = handler.initiateUpload([0x01], filetype: .activity)
        _ = handler.initiateUpload([0x02, 0x03], filetype: .activity)

        let next = try handler.elaborate(makeCreateFileStatus(fileIndex: 7, createStatus: .noSlots))
        #expect(next.count == 1)
        let create = try #require(next.first as? CreateFileMessage)
        #expect(create.fileSize == 2)
        #expect(handler.isUploading)
        #expect(!handler.isUploadIdle)
    }

    @Test
    func uploadWithUnalignedOffsetThrows() throws {
        let handler = FileTransferHandler()
        _ = handler.initiateUpload((0..<100).map { UInt8(truncatingIfNeeded: $0) }, filetype: .activity)
        _ = try handler.elaborate(makeCreateFileStatus(fileIndex: 7))

        #expect(throws: FileTransferError.unalignedUploadOffset(expected: 0, actual: 50)) {
            try handler.elaborate(makeUploadRequestStatus(dataOffset: 50))
        }
    }

    @Test
    func uploadWithoutActiveFragmentThrows() {
        let handler = FileTransferHandler()
        #expect(throws: FileTransferError.notUploading) {
            try handler.elaborate(makeCreateFileStatus(fileIndex: 7))
        }
    }

    // MARK: - Helpers

    private func makeEntry(
        fileIndex: UInt16,
        filetype: GarminFileType?,
        fileSize: UInt32 = 0,
        timestamp: UInt32 = 0
    ) -> DirectoryEntry {
        DirectoryEntry(
            fileIndex: fileIndex,
            filetype: filetype,
            fileNumber: 0,
            specificFlags: 0,
            fileFlags: 0,
            fileSize: fileSize,
            fileDate: GarminTimeUtils.garminTimestampToDate(timestamp)
        )
    }

    private func makeDownloadStatus(ack: Bool, maxFileSize: UInt32) -> DownloadRequestStatusMessage {
        DownloadRequestStatusMessage(
            originalMessage: .downloadRequest,
            status: ack ? .ack : .nak,
            downloadStatus: ack ? .ok : nil,
            maxFileSize: maxFileSize
        )
    }

    private func makeCreateFileStatus(
        fileIndex: UInt16,
        createStatus: CreateFileStatus = .ok
    ) -> CreateFileStatusMessage {
        CreateFileStatusMessage(
            originalMessage: .createFile,
            status: createStatus == .ok ? .ack : .nak,
            createStatus: createStatus == .ok ? .ok : createStatus,
            fileIndex: fileIndex,
            filetype: .activity,
            fileNumber: 0
        )
    }

    private func makeUploadRequestStatus(dataOffset: UInt32) -> UploadRequestStatusMessage {
        UploadRequestStatusMessage(
            originalMessage: .uploadRequest,
            status: .ack,
            uploadStatus: .ok,
            dataOffset: dataOffset,
            maxFileSize: 0,
            crcSeed: 0
        )
    }

    private func makeTransferDataStatus(dataOffset: UInt32) -> FileTransferDataStatusMessage {
        FileTransferDataStatusMessage(
            originalMessage: .fileTransferData,
            status: .ack,
            transferStatus: .ok,
            dataOffset: dataOffset,
            sendOutgoing: false
        )
    }

    private func makeDirectoryData(_ entries: [DirectoryEntry]) -> [UInt8] {
        var writer = MessageWriter()
        for entry in entries {
            writer.writeShort(entry.fileIndex)
            writer.writeByte(entry.filetype?.dataType ?? 200)
            writer.writeByte(entry.filetype?.subType ?? 9)
            writer.writeShort(entry.fileNumber)
            writer.writeByte(entry.specificFlags)
            writer.writeByte(entry.fileFlags)
            writer.writeInt(entry.fileSize)
            writer.writeInt(entry.fileDate.map(GarminTimeUtils.dateToGarminTimestamp) ?? 0)
        }
        return writer.bytes
    }

    private func fileAvailablePacket(filetype: GarminFileType) -> [UInt8] {
        var writer = MessageWriter()
        writer.writeShort(0x0011)
        writer.writeByte(filetype.dataType)
        writer.writeByte(filetype.subType)
        writer.writeShort(0)
        writer.writeByte(0)
        writer.writeByte(0)
        writer.writeInt(1024)
        writer.writeInt(0)
        return GFDIEnvelope.build(messageType: GarminMessageId.fileAvailable.rawValue, body: writer.bytes)
    }

    private func deliverDownload(_ handler: FileTransferHandler, data: [UInt8]) throws {
        _ = try handler.elaborate(FileTransferDataMessage(
            payload: data,
            dataOffset: 0,
            crc: ChecksumCalculator.computeCrc(0, data),
            sendOutgoing: false
        ))
    }
}
