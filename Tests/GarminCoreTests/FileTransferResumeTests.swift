/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Foundation
import Testing
@testable import GarminCore

@Suite("File transfer resume")
struct FileTransferResumeTests {
    @Test
    func interruptedDownloadResumesWithContinueRequestAndCompletes() throws {
        let handler = FileTransferHandler()
        let firstChunk = (0..<10).map { UInt8($0) }
        let secondChunk = (10..<20).map { UInt8($0) }

        _ = handler.downloadDirectoryEntry(makeEntry(fileIndex: 0x42, filetype: .activity, fileSize: 20))
        _ = try handler.elaborate(makeDownloadStatus(ack: true, maxFileSize: 20))
        _ = try handler.elaborate(makeChunk(firstChunk, offset: 0, crcSeed: 0))

        handler.suspendDownload()
        #expect(!handler.isDownloading)
        #expect(handler.isDownloadResumable)
        #expect(handler.resumableDownload?.data == firstChunk)

        let resume = try handler.resumeDownload()
        #expect(resume.fileIndex == 0x42)
        #expect(resume.requestType == .continue)
        #expect(resume.dataOffset == 10)
        #expect(resume.dataSize == 20)
        #expect(resume.crcSeed == ChecksumCalculator.computeCrc(0, firstChunk))
        #expect(handler.isDownloading)
        #expect(!handler.isDownloadResumable)

        _ = try handler.elaborate(makeDownloadStatus(ack: true, maxFileSize: 20))
        _ = try handler.elaborate(makeChunk(secondChunk, offset: 10, crcSeed: resume.crcSeed))

        #expect(!handler.isDownloading)
        #expect(handler.downloadedEvents.count == 1)
        #expect(handler.downloadedEvents.first?.data == firstChunk + secondChunk)
        #expect(handler.downloadedEvents.first?.success == true)
    }

    @Test
    func resumeWithoutSuspendedDownloadThrows() {
        let handler = FileTransferHandler()
        #expect(throws: FileTransferError.notDownloading) {
            try handler.resumeDownload()
        }
    }

    @Test
    func suspendWithoutActiveDownloadIsNoOp() {
        let handler = FileTransferHandler()
        handler.suspendDownload()
        #expect(!handler.isDownloadResumable)
    }

    @Test
    func statusAfterResumeRejectsConflictingFileSize() throws {
        let handler = FileTransferHandler()
        let chunk = (0..<10).map { UInt8($0) }

        _ = handler.downloadDirectoryEntry(makeEntry(fileIndex: 0x42, filetype: .activity, fileSize: 20))
        _ = try handler.elaborate(makeDownloadStatus(ack: true, maxFileSize: 20))
        _ = try handler.elaborate(makeChunk(chunk, offset: 0, crcSeed: 0))
        handler.suspendDownload()
        _ = try handler.resumeDownload()

        #expect(throws: FileTransferError.sizeAlreadySet) {
            try handler.elaborate(makeDownloadStatus(ack: true, maxFileSize: 999))
        }
    }

    @Test
    func failedStatusKeepsPartialDownloadResumable() throws {
        let handler = FileTransferHandler()
        let chunk = (0..<10).map { UInt8($0) }

        _ = handler.downloadDirectoryEntry(makeEntry(fileIndex: 0x42, filetype: .activity, fileSize: 20))
        _ = try handler.elaborate(makeDownloadStatus(ack: true, maxFileSize: 20))
        _ = try handler.elaborate(makeChunk(chunk, offset: 0, crcSeed: 0))
        _ = try handler.elaborate(makeDownloadStatus(ack: false, maxFileSize: 0))

        #expect(!handler.isDownloading)
        #expect(handler.isDownloadResumable)
        #expect(handler.downloadedEvents.first?.success == false)

        let resume = try handler.resumeDownload()
        #expect(resume.requestType == .continue)
        #expect(resume.dataOffset == 10)
        #expect(resume.crcSeed == ChecksumCalculator.computeCrc(0, chunk))

        _ = try handler.elaborate(makeDownloadStatus(ack: true, maxFileSize: 20))
        _ = try handler.elaborate(makeChunk((10..<20).map { UInt8($0) }, offset: 10, crcSeed: resume.crcSeed))

        #expect(handler.downloadedEvents.count == 2)
        #expect(handler.downloadedEvents.last?.success == true)
        #expect(handler.downloadedEvents.last?.data == chunk + (10..<20).map { UInt8($0) })
    }

    @Test
    func discardResumableDownloadDropsPartialData() throws {
        let handler = FileTransferHandler()
        _ = handler.downloadDirectoryEntry(makeEntry(fileIndex: 0x42, filetype: .activity, fileSize: 20))
        _ = try handler.elaborate(makeDownloadStatus(ack: true, maxFileSize: 20))
        handler.suspendDownload()

        handler.discardResumableDownload()

        #expect(!handler.isDownloadResumable)
        #expect(throws: FileTransferError.notDownloading) {
            try handler.resumeDownload()
        }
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

    private func makeChunk(_ payload: [UInt8], offset: UInt32, crcSeed: UInt16) -> FileTransferDataMessage {
        FileTransferDataMessage(
            payload: payload,
            dataOffset: offset,
            crc: ChecksumCalculator.computeCrc(crcSeed, payload),
            sendOutgoing: false
        )
    }
}
