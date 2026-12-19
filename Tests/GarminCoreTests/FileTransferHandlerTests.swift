/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Foundation
import Testing
@testable import GarminCore

@Suite("File transfer handler")
struct FileTransferHandlerTests {
    @Test
    func directoryListingQueuesOnlyPullableEntries() throws {
        let handler = FileTransferHandler()
        let request = handler.downloadDirectoryEntry(makeEntry(fileIndex: 0, filetype: .directory))
        #expect(request.fileIndex == 0)
        #expect(request.requestType == .new)

        _ = try handler.handle(makeDownloadStatus(ack: true, maxFileSize: 32))

        let data = makeDirectoryData([
            makeEntry(fileIndex: 0x10, filetype: .settings, fileSize: 64),
            makeEntry(fileIndex: 0x11, filetype: .activity, fileSize: 4096, timestamp: 1_700_000_000),
        ])
        try deliverDownload(handler, data: data)

        #expect(handler.lastDirectoryContainedFitFiles)
        #expect(handler.pendingDownloads.count == 1)
        #expect(handler.pendingDownloads.first?.filetype == .activity)
        #expect(handler.pendingDownloads.first?.fileIndex == 0x11)
        #expect(handler.pendingDownloads.first?.fileDate == GarminTimeUtils.garminTimestampToDate(1_700_000_000))
        #expect(!handler.isDownloading)
    }

    @Test
    func directoryListingSkipsAllNullAndUnknownTypes() throws {
        let handler = FileTransferHandler()
        _ = handler.downloadDirectoryEntry(makeEntry(fileIndex: 0, filetype: .directory))
        _ = try handler.handle(makeDownloadStatus(ack: true, maxFileSize: 48))

        let data = makeDirectoryData([
            DirectoryEntry(
                fileIndex: 0,
                filetype: .directory,
                fileNumber: 0,
                specificFlags: 0,
                fileFlags: 0,
                fileSize: 0,
                fileDate: nil
            ),
            makeEntry(fileIndex: 0x12, filetype: nil, fileSize: 10),
            makeEntry(fileIndex: 0x13, filetype: .monitor, fileSize: 20),
        ])
        try deliverDownload(handler, data: data)

        #expect(handler.pendingDownloads.count == 1)
        #expect(handler.pendingDownloads.first?.filetype == .monitor)
    }

    @Test
    func fetchUnknownFilesQueuesNonPullableEntries() throws {
        let handler = FileTransferHandler(fetchUnknownFiles: true)
        _ = handler.downloadDirectoryEntry(makeEntry(fileIndex: 0, filetype: .directory))
        _ = try handler.handle(makeDownloadStatus(ack: true, maxFileSize: 16))

        let data = makeDirectoryData([
            makeEntry(fileIndex: 0x14, filetype: .settings, fileSize: 64),
        ])
        try deliverDownload(handler, data: data)

        #expect(handler.pendingDownloads.count == 1)
        #expect(handler.pendingDownloads.first?.filetype == .settings)
    }

    @Test
    func downloadAccumulatesChunksAndCompletes() throws {
        let handler = FileTransferHandler()
        let entry = makeEntry(fileIndex: 0x10, filetype: .activity, fileSize: 4096)
        _ = handler.downloadDirectoryEntry(entry)
        _ = try handler.handle(makeDownloadStatus(ack: true, maxFileSize: 8))

        let first = [UInt8](1...5)
        let second = [UInt8](6...8)
        _ = try handler.handle(FileTransferDataMessage(
            payload: first,
            dataOffset: 0,
            crc: ChecksumCalculator.computeCrc(0, first),
            sendOutgoing: false
        ))
        #expect(handler.isDownloading)

        try handler.handle(FileTransferDataMessage(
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
        _ = try handler.handle(makeDownloadStatus(ack: false, maxFileSize: 0))

        #expect(!handler.isDownloading)
        #expect(handler.downloadedEvents.count == 1)
        #expect(handler.downloadedEvents.first?.success == false)
        #expect(handler.downloadedEvents.first?.data == nil)
    }

    @Test
    func downloadRejectsCrcMismatch() throws {
        let handler = FileTransferHandler()
        _ = handler.downloadDirectoryEntry(makeEntry(fileIndex: 0x10, filetype: .activity))
        _ = try handler.handle(makeDownloadStatus(ack: true, maxFileSize: 4))

        let payload = [UInt8](1...4)
        let expectedCrc = ChecksumCalculator.computeCrc(0, payload)
        #expect(throws: FileTransferError.crcMismatch(expected: expectedCrc, actual: expectedCrc ^ 0xFFFF)) {
            try handler.handle(FileTransferDataMessage(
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
        _ = try handler.handle(makeDownloadStatus(ack: true, maxFileSize: 8))

        let payload = [UInt8](1...4)
        _ = try handler.handle(FileTransferDataMessage(
            payload: payload,
            dataOffset: 0,
            crc: ChecksumCalculator.computeCrc(0, payload),
            sendOutgoing: false
        ))

        #expect(throws: FileTransferError.offsetMismatch(expected: 4, actual: 0)) {
            try handler.handle(FileTransferDataMessage(
                payload: payload,
                dataOffset: 0,
                crc: ChecksumCalculator.computeCrc(0, payload),
                sendOutgoing: false
            ))
        }
    }

    @Test
    func downloadWithoutActiveFragmentThrows() {
        let handler = FileTransferHandler()
        #expect(throws: FileTransferError.notDownloading) {
            try handler.handle(makeDownloadStatus(ack: true, maxFileSize: 4))
        }
    }

    @Test
    func downloadRejectsOversizedMaxFileSize() throws {
        let handler = FileTransferHandler()
        _ = handler.downloadDirectoryEntry(makeEntry(fileIndex: 0x10, filetype: .activity))
        #expect(throws: FileTransferError.fileSizeTooLarge(0xFFFFFFFF)) {
            try handler.handle(makeDownloadStatus(ack: true, maxFileSize: 0xFFFFFFFF))
        }
        #expect(handler.isDownloading)
    }

    @Test
    func uploadFlowSendsChunksUntilSyncComplete() throws {
        let handler = FileTransferHandler()
        let contents = (0..<400).map { UInt8(truncatingIfNeeded: $0) }
        let create = handler.initiateUpload(contents, filetype: .activity)
        #expect(create.fileSize == 400)
        #expect(create.outgoingMessage != nil)
        #expect(handler.isUploading)

        let uploadRequest = try #require(
            try handler.handle(makeCreateFileStatus(fileIndex: 7)).first as? UploadRequestMessage
        )
        #expect(uploadRequest.fileIndex == 7)
        #expect(uploadRequest.size == 400)

        let chunk = try #require(
            try handler.handle(makeUploadRequestStatus(dataOffset: 0)).first as? FileTransferDataMessage
        )
        let firstPayload = Array(contents[0..<362])
        #expect(chunk.payload == firstPayload)
        #expect(chunk.dataOffset == 0)
        #expect(chunk.crc == ChecksumCalculator.computeCrc(0, firstPayload))

        let chunk2 = try #require(
            try handler.handle(makeTransferDataStatus(dataOffset: 362)).first as? FileTransferDataMessage
        )
        let secondPayload = Array(contents[362..<400])
        #expect(chunk2.payload == secondPayload)
        #expect(chunk2.dataOffset == 362)
        #expect(chunk2.crc == ChecksumCalculator.computeCrc(chunk.crc, secondPayload))

        let completion = try handler.handle(makeTransferDataStatus(dataOffset: 400))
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

        _ = try handler.handle(makeCreateFileStatus(fileIndex: 7))
        _ = try handler.handle(makeUploadRequestStatus(dataOffset: 0))
        _ = try handler.handle(makeTransferDataStatus(dataOffset: 362))
        let completion = try handler.handle(makeTransferDataStatus(dataOffset: 400))

        #expect(completion.count == 2)
        let nextCreate = try #require(completion.first as? CreateFileMessage)
        #expect(nextCreate.fileSize == 10)
        #expect(nextCreate.filetype == .settings)
        #expect(nextCreate.outgoingMessage != nil)
        #expect(completion.last is SystemEventMessage)
        #expect(handler.isUploading)

        let uploadRequest = try #require(
            try handler.handle(makeCreateFileStatus(fileIndex: 8)).first as? UploadRequestMessage
        )
        #expect(uploadRequest.fileIndex == 8)
        #expect(uploadRequest.size == 10)
    }

    @Test
    func uploadFailureAdvancesToQueuedFile() throws {
        let handler = FileTransferHandler()
        _ = handler.initiateUpload([0x01], filetype: .activity)
        _ = handler.initiateUpload([0x02, 0x03], filetype: .activity)

        let next = try handler.handle(makeCreateFileStatus(fileIndex: 7, createStatus: .noSlots))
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
        _ = try handler.handle(makeCreateFileStatus(fileIndex: 7))

        #expect(throws: FileTransferError.unalignedUploadOffset(expected: 0, actual: 50)) {
            try handler.handle(makeUploadRequestStatus(dataOffset: 50))
        }
    }

    @Test
    func uploadWithoutActiveFragmentThrows() {
        let handler = FileTransferHandler()
        #expect(throws: FileTransferError.notUploading) {
            try handler.handle(makeCreateFileStatus(fileIndex: 7))
        }
    }

    @Test
    func fileAvailableQueuesPullableEntry() throws {
        let handler = FileTransferHandler()
        var writer = MessageWriter()
        writer.writeShort(0x0011)
        writer.writeByte(128)
        writer.writeByte(4)
        writer.writeShort(0)
        writer.writeByte(0)
        writer.writeByte(0)
        writer.writeInt(1024)
        writer.writeInt(0)
        let packet = GFDIEnvelope.build(messageType: GarminMessageId.fileAvailable.rawValue, body: writer.bytes)
        let message = try #require(try GFDIParser.parseIncoming(packet) as? FileAvailableMessage)

        try handler.handle(message)

        #expect(handler.pendingDownloads.count == 1)
        #expect(handler.pendingDownloads.first?.filetype == .activity)
    }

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

    private func deliverDownload(_ handler: FileTransferHandler, data: [UInt8]) throws {
        _ = try handler.handle(FileTransferDataMessage(
            payload: data,
            dataOffset: 0,
            crc: ChecksumCalculator.computeCrc(0, data),
            sendOutgoing: false
        ))
    }
}
