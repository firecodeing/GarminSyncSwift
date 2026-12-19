/*  Copyright (C) 2024-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */
#if canImport(Compression)
import Compression
#endif
import Foundation
import Testing
@testable import GarminCore

private final class TransferMockTransport: CommunicatorTransport {
    var written: [[UInt8]] = []

    func write(_ data: [UInt8]) {
        written.append(data)
    }

    func enableNotifications(for characteristic: UUID) {}
}

@Suite("File v2 transfer handler")
struct FileV2TransferHandlerTests {
    private let receive = Self.uuid("6A4E2810-667B-11E3-949A-0800200C9A66")
    private let transmit = Self.uuid("6A4E2820-667B-11E3-949A-0800200C9A66")

    private static func uuid(_ string: String) -> UUID {
        guard let uuid = UUID(uuidString: string) else {
            preconditionFailure("Invalid UUID fixture: \(string)")
        }
        return uuid
    }

    private func makeCommunicator() -> (CommunicatorV2, TransferMockTransport) {
        let transport = TransferMockTransport()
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

    @Test
    func transferRequestIsWrittenOnServiceConnect() {
        let (communicator, transport) = makeCommunicator()
        let handler = FileV2TransferHandler(communicator: communicator, transferHandle: 0x1234)

        connectService(communicator, handler: handler, service: .fileTransfer2, mlHandle: 0x05)

        #expect(transport.written.last == [0x05, 0x00, 0x00, 0x34, 0x12, 0x00, 0x00])
    }

    @Test
    func exhaustedServicesSignalCloseWithoutStart() {
        let (communicator, _) = makeCommunicator()
        var handlers: [FileV2TransferHandler] = []
        for index in 0..<7 {
            handlers.append(FileV2TransferHandler(communicator: communicator, transferHandle: UInt32(index)))
        }

        #expect(handlers.prefix(6).allSatisfy { !$0.didStart })
        #expect(!handlers[6].didStart)
        #expect(handlers.allSatisfy { $0.completedFiles.isEmpty })
    }

    @Test
    func emptyTransferYieldsNoFiles() {
        let (communicator, _) = makeCommunicator()
        let handler = FileV2TransferHandler(communicator: communicator, transferHandle: 7)
        connectService(communicator, handler: handler, service: .fileTransfer2, mlHandle: 0x05)

        _ = communicator.didReceive(from: receive, closeHandleResponsePacket(.fileTransfer2, handle: 0x05))

        #expect(handler.completedFiles.isEmpty)
        #expect(handler.receivedData.isEmpty)
    }

    @Test
    func invalidZlibDataYieldsFailedFile() {
        let (communicator, _) = makeCommunicator()
        let handler = FileV2TransferHandler(communicator: communicator, transferHandle: 7)
        connectService(communicator, handler: handler, service: .fileTransfer2, mlHandle: 0x05)

        _ = communicator.didReceive(from: receive, [0x05, 0x01, 0x02, 0x03])
        _ = communicator.didReceive(from: receive, closeHandleResponsePacket(.fileTransfer2, handle: 0x05))

        #expect(handler.completedFiles.count == 1)
        #expect(handler.completedFiles[0].transferHandle == 7)
        #expect(handler.completedFiles[0].success == false)
    }

    @Test
    func excessiveDataIsRejected() {
        let (communicator, _) = makeCommunicator()
        let handler = FileV2TransferHandler(communicator: communicator, transferHandle: 7)
        connectService(communicator, handler: handler, service: .fileTransfer2, mlHandle: 0x05)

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
        let handler = FileV2TransferHandler(communicator: communicator, transferHandle: 0x4321)
        connectService(communicator, handler: handler, service: .fileTransfer2, mlHandle: 0x05)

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
