import Foundation
import GarminCore
import GarminProtobuf

extension BLEGarminRepository {
    struct IncomingProtobufChunks {
        var buffer: [UInt8]
        var receivedRanges: [(Int, Int)] = []
        var expectedTotal: Int

        init(expectedTotal total: Int) {
            buffer = Array(repeating: 0, count: total)
            expectedTotal = total
        }

        mutating func addChunk(offset: UInt32, data: [UInt8]) {
            let start = Int(offset)
            guard start >= 0, start + data.count <= expectedTotal else { return }
            for (i, byte) in data.enumerated() {
                buffer[start + i] = byte
            }
            receivedRanges.append((start, start + data.count))
        }

        var isComplete: Bool {
            guard !receivedRanges.isEmpty else { return false }
            let sorted = receivedRanges.sorted { $0.0 < $1.0 }
            var covered = 0
            for (start, end) in sorted {
                if start > covered { return false }
                covered = max(covered, end)
            }
            return covered >= expectedTotal
        }
    }

    func handleGFIDPacket(_ packet: [UInt8]) {
        print("DEBUG: handleGFIDPacket — \(packet.count) bytes")
        guard communicator != nil else { return }
        guard let message = try? GFDIParser.parseIncoming(packet) else { return }
        if let ack = message.ackBytestream {
            communicator?.sendMessage(ack)
        }
        guard let protobuf = message as? ProtobufMessage else { return }
        print("DEBUG: ProtobufMessage requestId=\(protobuf.requestId) isComplete=\(protobuf.isComplete)")
        guard let smart = reassembleProtobuf(protobuf) else { return }
        print("DEBUG: smart parsed, hasFileAccessService=\(smart.hasFileAccessService)")
        guard smart.hasFileAccessService else { return }
        let service = smart.fileAccessService
        collectDiscoveredFiles(from: service)
        for reply in fileSyncHandler.handle(service) {
            var replySmart = GDI_Proto_Smart_Smart()
            replySmart.fileAccessService = reply
            sendSmart(replySmart)
        }
        processPendingDownloads()
        processAwaitingTransferHandles()
    }

    func reassembleProtobuf(_ protobuf: ProtobufMessage) -> GDI_Proto_Smart_Smart? {
        if protobuf.isComplete {
            return parseSmart(protobuf.messageBytes)
        }
        var chunks = incomingChunks[protobuf.requestId]
            ?? IncomingProtobufChunks(expectedTotal: Int(protobuf.totalProtobufLength))
        chunks.addChunk(offset: protobuf.dataOffset, data: protobuf.messageBytes)
        guard chunks.isComplete else {
            incomingChunks[protobuf.requestId] = chunks
            return nil
        }
        incomingChunks.removeValue(forKey: protobuf.requestId)
        return parseSmart(chunks.buffer)
    }

    func parseSmart(_ bytes: [UInt8]) -> GDI_Proto_Smart_Smart? {
        try? GDI_Proto_Smart_Smart(serializedData: Data(bytes))
    }

    func sendSmart(_ smart: GDI_Proto_Smart_Smart) {
        guard let communicator else {
            print("DEBUG: sendSmart — no communicator")
            return
        }
        print("DEBUG: sendSmart — hasGFDIHandle=\(communicator.hasGFDIHandle)")
        do {
            let data = try smart.serializedData()
            let message = ProtobufMessage(
                garminMessage: .protobufRequest,
                requestId: nextRequestId,
                dataOffset: 0,
                totalProtobufLength: UInt32(data.count),
                messageBytes: [UInt8](data)
            )
            nextRequestId &+= 1
            communicator.sendMessage(message.packet)
            print("DEBUG: sendSmart — sent requestId=\(message.requestId), \(data.count) bytes")
        } catch {
            print("DEBUG: sendSmart — encode error: \(error)")
            syncStateSubject.send(.failed("Could not encode request"))
        }
    }
}
