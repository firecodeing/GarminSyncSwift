/*  Copyright (C) 2024-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */
#if canImport(Compression)
import Compression
#endif
import Foundation
import Testing
@testable import GarminCore

@Suite("File v2 transfer handler")
struct FileV2TransferHandlerTests {
    private let receive = UUID(uuidString: "6A4E2810-667B-11E3-949A-0800200C9A66")!
    private let transmit = UUID(uuidString: "6A4E2820-667B-11E3-949A-0800200C9A66")!

    private func makeCommunicator() -> (CommunicatorV2, CommunicatorTransportMock) {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        _ = communicator.start(discovered: DiscoveredMLCharacteristics(
            notifiable: [receive],
            writable: [transmit]
        ))
        return (communicator, transport)
    }

    private func registerResponsePacket(_ service: CommunicatorService, handle: UInt8) -> [UInt8] {
        var writer = MessageWriter()
        writer.writeByte(HandleRequestType.registerMLResp.rawValue)
        writer.writeLong(HandleManagementMessage.clientID)
        writer.writeShort(service.rawValue)
        writer.writeByte(0)
        writer.writeByte(handle)
        return [0x00] + writer.bytes
    }

    private func rejectedRegisterResponsePacket(_ service: CommunicatorService) -> [UInt8] {
        var writer = MessageWriter()
        writer.writeByte(HandleRequestType.registerMLResp.rawValue)
        writer.writeLong(HandleManagementMessage.clientID)
        writer.writeShort(service.rawValue)
        writer.writeByte(1)
        writer.writeByte(0)
        return [0x00] + writer.bytes
    }

    private func closeHandleResponsePacket(_ service: CommunicatorService, handle: UInt8) -> [UInt8] {
        var writer = MessageWriter()
        writer.writeByte(HandleRequestType.closeHandleResp.rawValue)
        writer.writeLong(HandleManagementMessage.clientID)
        writer.writeShort(service.rawValue)
        writer.writeByte(handle)
        writer.writeByte(0)
        return [0x00] + writer.bytes
    }

    private func connectService(
        _ communicator: CommunicatorV2,
        handler: FileV2TransferHandler,
        service: CommunicatorService,
        mlHandle: UInt8
    ) {
        _ = communicator.didReceive(from: receive, registerResponsePacket(service, handle: mlHandle))
        #expect(handler.didStart)
    }

    /// Builds a handler with its transfer handle already attached, as when the
    /// pull item response arrives before the service registration completes.
    private func makeHandler(
        communicator: CommunicatorV2,
        transferHandle: UInt32
    ) -> FileV2TransferHandler {
        let handler = FileV2TransferHandler(communicator: communicator)
        handler.beginTransfer(handle: transferHandle)
        handler.start()
        return handler
    }

    /// Builds a handler that registered its transfer service, as the download
    /// queue does before it sends the pull request.
    private func makeConnectedHandler(
        communicator: CommunicatorV2,
        transferHandle: UInt32
    ) -> FileV2TransferHandler {
        let handler = makeHandler(communicator: communicator, transferHandle: transferHandle)
        _ = communicator.didReceive(
            from: receive,
            registerResponsePacket(.fileTransfer2, handle: 0x05)
        )
        return handler
    }

    @Test
    func transferRequestIsWrittenOnServiceConnect() {
        let (communicator, transport) = makeCommunicator()
        let handler = makeHandler(communicator: communicator, transferHandle: 0x1234)

        connectService(communicator, handler: handler, service: .fileTransfer2, mlHandle: 0x05)

        #expect(transport.writeDataUInt8VoidReceivedInvocations.last == [0x05, 0x00, 0x00, 0x34, 0x12, 0x00, 0x00])
    }

    @Test
    func exhaustedServicesYieldFailedFiles() {
        let (communicator, _) = makeCommunicator()
        var handlers: [FileV2TransferHandler] = []
        for index in 0..<7 {
            handlers.append(makeHandler(communicator: communicator, transferHandle: UInt32(index)))
        }

        #expect(handlers.prefix(6).allSatisfy { !$0.didStart })
        #expect(!handlers[6].didStart)
        // The seventh registration finds no free file-transfer service, so it
        // closes synchronously: the item fails and the queue moves on.
        #expect(handlers.prefix(6).allSatisfy { $0.completedFiles.isEmpty })
        #expect(handlers[6].completedFiles.count == 1)
        #expect(handlers[6].completedFiles[0].success == false)
        var delivered: [FileV2DownloadedData] = []
        handlers[6].onComplete = { delivered.append($0) }
        #expect(delivered.count == 1)
    }

    @Test
    func rejectedRegistrationYieldsFailedFile() throws {
        let (communicator, _) = makeCommunicator()
        let handler = makeHandler(communicator: communicator, transferHandle: 7)
        var completed: [FileV2DownloadedData] = []
        handler.onComplete = { completed.append($0) }

        // The watch rejects the file-transfer service registration with a
        // non-zero status; the handler must terminate with one failed file.
        _ = communicator.didReceive(from: receive, rejectedRegisterResponsePacket(.fileTransfer2))

        try #require(handler.completedFiles.count == 1)
        #expect(handler.completedFiles[0].transferHandle == 7)
        #expect(handler.completedFiles[0].success == false)
        #expect(handler.completedFiles[0].data.isEmpty)
        try #require(completed.count == 1)
        #expect(completed[0].transferHandle == 7)
        #expect(completed[0].success == false)
        #expect(!handler.didStart)
    }

    @Test
    func zeroByteCloseFailsTheItem() throws {
        let (communicator, _) = makeCommunicator()
        let handler = makeHandler(communicator: communicator, transferHandle: 7)
        var completed: [FileV2DownloadedData] = []
        handler.onComplete = { completed.append($0) }
        connectService(communicator, handler: handler, service: .fileTransfer2, mlHandle: 0x05)

        // A zero-byte close means the watch never streamed anything: the item
        // fails so the queue moves on instead of stalling on the slot.
        _ = communicator.didReceive(from: receive, closeHandleResponsePacket(.fileTransfer2, handle: 0x05))

        #expect(handler.completedFiles.count == 1)
        #expect(handler.completedFiles[0].transferHandle == 7)
        #expect(handler.completedFiles[0].success == false)
        #expect(handler.receivedData.isEmpty)
        #expect(completed.count == 1)
    }

    @Test
    func handleAttachedAfterConnectWritesTheRequest() {
        let (communicator, transport) = makeCommunicator()
        let handler = FileV2TransferHandler(communicator: communicator)
        handler.start()

        // The service is registered before the pull request goes out, so the
        // handle arrives after the service is already connected.
        connectService(communicator, handler: handler, service: .fileTransfer2, mlHandle: 0x05)
        #expect(handler.completedFiles.isEmpty)

        handler.beginTransfer(handle: 0x0021)

        #expect(transport.writeDataUInt8VoidReceivedInvocations.last == [0x05, 0x00, 0x00, 0x21, 0x00, 0x00, 0x00])
    }

    @Test
    func abortClosesTheServiceAndFailsTheItem() {
        let (communicator, transport) = makeCommunicator()
        let handler = makeConnectedHandler(communicator: communicator, transferHandle: 9)

        handler.abort(reason: "test")

        #expect(handler.completedFiles.count == 1)
        #expect(handler.completedFiles[0].success == false)
        let closeRequest = transport.writeDataUInt8VoidReceivedInvocations.last
        #expect(closeRequest?.first == 0x00)
        #expect(closeRequest?[1] == HandleRequestType.closeHandleReq.rawValue)
    }

    @Test
    func firstMessageStartingWithZeroBytesIsSkippedNotBuffered() throws {
        let (communicator, _) = makeCommunicator()
        let handler = makeHandler(communicator: communicator, transferHandle: 7)
        connectService(communicator, handler: handler, service: .fileTransfer2, mlHandle: 0x05)

        // T1: the first message starts with 00 00 00: it is skipped and not
        // buffered into the payload.
        _ = communicator.didReceive(from: receive, [0x05, 0x00, 0x00, 0x00])
        #expect(handler.receivedData.isEmpty)
    }

    @Test
    func unexpectedFirstMessageIsIgnoredUntilClose() throws {
        let (communicator, _) = makeCommunicator()
        let handler = makeHandler(communicator: communicator, transferHandle: 7)
        var completed: [FileV2DownloadedData] = []
        handler.onComplete = { completed.append($0) }
        connectService(communicator, handler: handler, service: .fileTransfer2, mlHandle: 0x05)

        // T1, Android parity: a first message that is not the short all-zero
        // header is ignored without buffering and without failing the
        // transfer; the service stays open.
        _ = communicator.didReceive(from: receive, [0x05, 0x01, 0x02, 0x03])
        #expect(handler.completedFiles.isEmpty)
        #expect(completed.isEmpty)
        #expect(handler.receivedData.isEmpty)

        // The close then fails the item with zero bytes.
        _ = communicator.didReceive(from: receive, closeHandleResponsePacket(.fileTransfer2, handle: 0x05))
        try #require(handler.completedFiles.count == 1)
        #expect(handler.completedFiles[0].transferHandle == 7)
        #expect(handler.completedFiles[0].success == false)
        try #require(completed.count == 1)
        #expect(completed[0].success == false)
    }

    @Test
    func invalidZlibDataYieldsFailedFile() {
        let (communicator, _) = makeCommunicator()
        let handler = makeHandler(communicator: communicator, transferHandle: 7)
        connectService(communicator, handler: handler, service: .fileTransfer2, mlHandle: 0x05)

        // T1: the first message is the skipped 00 00 00 prefix; the next
        // chunk is not valid zlib data.
        _ = communicator.didReceive(from: receive, [0x05, 0x00, 0x00, 0x00])
        _ = communicator.didReceive(from: receive, [0x05, 0x01, 0x02, 0x03])
        _ = communicator.didReceive(from: receive, closeHandleResponsePacket(.fileTransfer2, handle: 0x05))

        #expect(handler.completedFiles.count == 1)
        #expect(handler.completedFiles[0].transferHandle == 7)
        #expect(handler.completedFiles[0].success == false)
    }

    @Test
    func excessiveDataIsRejected() {
        let (communicator, _) = makeCommunicator()
        let handler = makeHandler(communicator: communicator, transferHandle: 7)
        connectService(communicator, handler: handler, service: .fileTransfer2, mlHandle: 0x05)

        // T1: the first message is the skipped 00 00 00 prefix.
        handler.onMessage([0x00, 0x00, 0x00])

        // Fill the buffer to the handler's 100 MiB cap (maxBufferedDataSize) in 1 MiB chunks.
        let chunk = [UInt8](repeating: 0x41, count: 1024 * 1024)
        for _ in 0..<100 {
            handler.onMessage(chunk)
        }
        #expect(handler.receivedData.count == 100 * 1024 * 1024)

        // One byte over the cap drops the buffer and latches the transfer as failed;
        // further messages are ignored.
        handler.onMessage([0x42])
        #expect(handler.receivedData.isEmpty)
        handler.onMessage(chunk)
        #expect(handler.receivedData.isEmpty)

        _ = communicator.didReceive(from: receive, closeHandleResponsePacket(.fileTransfer2, handle: 0x05))

        #expect(handler.completedFiles.count == 1)
        #expect(handler.completedFiles[0].transferHandle == 7)
        #expect(handler.completedFiles[0].success == false)
    }

    #if canImport(Compression)
    @Test
    func completedFileIsInflatedOnServiceClose() throws {
        let original = (0..<2048).map { UInt8(truncatingIfNeeded: $0 * 7) }
        guard let compressed = Self.zlibCompressed(original) else {
            Issue.record("failed to build zlib fixture")
            return
        }
        let (communicator, _) = makeCommunicator()
        let handler = makeHandler(communicator: communicator, transferHandle: 0x4321)
        connectService(communicator, handler: handler, service: .fileTransfer2, mlHandle: 0x05)

        // T1: the first message is the skipped 00 00 00 prefix.
        _ = communicator.didReceive(from: receive, [0x05, 0x00, 0x00, 0x00])

        let midpoint = compressed.index(compressed.startIndex, offsetBy: compressed.count / 2)
        _ = communicator.didReceive(from: receive, [0x05] + Array(compressed[..<midpoint]))
        _ = communicator.didReceive(from: receive, [0x05] + Array(compressed[midpoint...]))
        _ = communicator.didReceive(from: receive, closeHandleResponsePacket(.fileTransfer2, handle: 0x05))

        #expect(handler.completedFiles.count == 1)
        #expect(handler.completedFiles[0].transferHandle == 0x4321)
        #expect(handler.completedFiles[0].success == true)
        #expect(handler.completedFiles[0].data == original)
    }

    private static func zlibCompressed(_ data: [UInt8]) -> [UInt8]? {
        let destinationSize = data.count + 1_024
        var destination = [UInt8](repeating: 0, count: destinationSize)
        let encodedSize = data.withUnsafeBufferPointer { source in
            destination.withUnsafeMutableBufferPointer { destinationBuffer in
                guard let destinationBase = destinationBuffer.baseAddress, let sourceBase = source.baseAddress else {
                    return 0
                }
                return compression_encode_buffer(
                    destinationBase,
                    destinationSize,
                    sourceBase,
                    data.count,
                    nil,
                    COMPRESSION_ZLIB
                )
            }
        }
        guard encodedSize > 0 else { return nil }
        return [0x78, 0x9C] + destination[0..<encodedSize]
    }
    #endif
}
