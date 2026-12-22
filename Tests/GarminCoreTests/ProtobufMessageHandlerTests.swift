/*  Copyright (C) 2025-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Foundation
import GarminProtobuf
import Testing
@testable import GarminCore

@Suite("Protobuf message handler")
struct ProtobufMessageHandlerTests {
    private func smartWithTransferStatusRequest() -> GDI_Proto_Smart_Smart {
        var service = GDI_Proto_FileAccess_Service()
        service.transferStatusRequest = GDI_Proto_FileAccess_TransferStatusRequest()
        var smart = GDI_Proto_Smart_Smart()
        smart.fileAccessService = service
        return smart
    }

    private func incomingMessage(for smart: GDI_Proto_Smart_Smart, requestId: UInt16 = 1) -> ProtobufMessage? {
        guard let data = try? smart.serializedData() else { return nil }
        return ProtobufMessage(
            garminMessage: .protobufResponse,
            requestId: requestId,
            dataOffset: 0,
            totalProtobufLength: UInt32(data.count),
            messageBytes: [UInt8](data)
        )
    }

    @Test
    func nonProtobufMessageYieldsNoFollowup() {
        let handler = ProtobufMessageHandler()
        var notified = false
        handler.onFileAccessService = { _ in notified = true }

        #expect(handler.handle(UnhandledMessage(rawMessageType: 4999)) == nil)
        #expect(!notified)
    }

    @Test
    func completeMessageElaboratesFileAccessService() throws {
        let handler = ProtobufMessageHandler()
        var receivedService: GDI_Proto_FileAccess_Service?
        handler.onFileAccessService = { receivedService = $0 }
        let message = try #require(incomingMessage(for: smartWithTransferStatusRequest()))

        let followup = try #require(handler.handle(message) as? ProtobufMessage)
        #expect(receivedService?.hasTransferStatusRequest == true)
        let smart = try GDI_Proto_Smart_Smart(serializedData: Data(followup.messageBytes))
        #expect(smart.fileAccessService.hasTransferStatusResponse)
    }

    @Test
    func messageWithoutReplyYieldsNoFollowupButNotifies() {
        let handler = ProtobufMessageHandler()
        var notified = false
        var syncButtonPressed = false
        handler.onFileAccessService = { _ in notified = true }
        handler.onSyncButtonPressed = { syncButtonPressed = true }
        var service = GDI_Proto_FileAccess_Service()
        service.syncButtonNotification = GDI_Proto_FileAccess_SyncButtonNotification()
        var smart = GDI_Proto_Smart_Smart()
        smart.fileAccessService = service
        guard let message = incomingMessage(for: smart) else {
            Issue.record("Could not encode test message")
            return
        }

        #expect(handler.handle(message) == nil)
        #expect(notified)
        #expect(syncButtonPressed)
    }

    @Test
    func chunkedMessageIsReassembled() throws {
        let handler = ProtobufMessageHandler()
        var notified = false
        handler.onFileAccessService = { _ in notified = true }
        guard let data = try? smartWithTransferStatusRequest().serializedData() else {
            Issue.record("Could not encode test message")
            return
        }
        let split = data.count / 2
        let first = ProtobufMessage(
            garminMessage: .protobufResponse,
            requestId: 7,
            dataOffset: 0,
            totalProtobufLength: UInt32(data.count),
            messageBytes: [UInt8](data[..<split])
        )
        let second = ProtobufMessage(
            garminMessage: .protobufResponse,
            requestId: 7,
            dataOffset: UInt32(split),
            totalProtobufLength: UInt32(data.count),
            messageBytes: [UInt8](data[split...])
        )

        #expect(handler.handle(first) == nil)
        #expect(!notified)
        #expect(handler.handle(second) is ProtobufMessage)
        #expect(notified)
    }

    @Test
    func resetPaginationDropsBufferedChunks() {
        let handler = ProtobufMessageHandler()
        var notified = false
        handler.onFileAccessService = { _ in notified = true }
        guard let data = try? smartWithTransferStatusRequest().serializedData() else {
            Issue.record("Could not encode test message")
            return
        }
        let split = data.count / 2
        let first = ProtobufMessage(
            garminMessage: .protobufResponse,
            requestId: 7,
            dataOffset: 0,
            totalProtobufLength: UInt32(data.count),
            messageBytes: [UInt8](data[..<split])
        )
        let second = ProtobufMessage(
            garminMessage: .protobufResponse,
            requestId: 7,
            dataOffset: UInt32(split),
            totalProtobufLength: UInt32(data.count),
            messageBytes: [UInt8](data[split...])
        )

        #expect(handler.handle(first) == nil)
        handler.resetPagination()
        #expect(handler.handle(second) == nil)
        #expect(!notified)
    }

    @Test
    func wrapAssignsIncrementingRequestIds() throws {
        let handler = ProtobufMessageHandler()
        let smart = smartWithTransferStatusRequest()
        let first = try #require(handler.wrap(smart))
        let second = try #require(handler.wrap(smart))

        #expect(first.requestId == 1)
        #expect(second.requestId == 2)
        #expect(first.garminMessage == .protobufRequest)
        #expect(first.isComplete)
    }

    @Test
    func wrapServiceEnclosesFileAccessService() throws {
        let handler = ProtobufMessageHandler()
        var service = GDI_Proto_FileAccess_Service()
        service.transferStatusRequest = GDI_Proto_FileAccess_TransferStatusRequest()

        let message = try #require(handler.wrap(service))
        let smart = try GDI_Proto_Smart_Smart(serializedData: Data(message.messageBytes))
        #expect(smart.fileAccessService.hasTransferStatusRequest)
    }

    @Test
    func deviceStatusBatteryResponseReportsLevel() throws {
        let handler = ProtobufMessageHandler()
        var receivedLevel: Int?
        handler.onBatteryLevel = { receivedLevel = $0 }
        var response = GDI_Proto_DeviceStatus_RemoteDeviceBatteryStatusResponse()
        response.status = .ok
        response.currentBatteryLevel = 85
        var service = GDI_Proto_DeviceStatus_DeviceStatusService()
        service.remoteDeviceBatteryStatusResponse = response
        var smart = GDI_Proto_Smart_Smart()
        smart.deviceStatusService = service
        guard let message = incomingMessage(for: smart) else {
            Issue.record("Could not encode test message")
            return
        }

        #expect(handler.handle(message) == nil)
        #expect(receivedLevel == 85)
    }

    @Test
    func deviceStatusResponseWithoutLevelReportsNothing() throws {
        let handler = ProtobufMessageHandler()
        var called = false
        handler.onBatteryLevel = { _ in called = true }
        var response = GDI_Proto_DeviceStatus_RemoteDeviceBatteryStatusResponse()
        response.status = .ok
        var service = GDI_Proto_DeviceStatus_DeviceStatusService()
        service.remoteDeviceBatteryStatusResponse = response
        var smart = GDI_Proto_Smart_Smart()
        smart.deviceStatusService = service
        guard let message = incomingMessage(for: smart) else {
            Issue.record("Could not encode test message")
            return
        }

        #expect(handler.handle(message) == nil)
        #expect(!called)
    }

    @Test
    func requestBatteryStatusBuildsDeviceStatusRequest() {
        let handler = ProtobufMessageHandler()

        let smart = handler.requestBatteryStatus()
        #expect(smart.hasDeviceStatusService)
        #expect(smart.deviceStatusService.hasRemoteDeviceBatteryStatusRequest)
        #expect(!smart.hasFileAccessService)
    }

    // MARK: - Outgoing chunking (M6, AC-7, AC-8, FLAG-2, FLAG-3)

    @Test
    func wrapChunksPayloadLargerThanMaxChunkSize() throws {
        let handler = ProtobufMessageHandler()
        handler.setMaxPacketSize(23) // maxChunkSize = 3
        // The test Smart serializes to 5 bytes (da 02 02 2a 00), so a
        // maxChunkSize of 3 exercises the chunking path.
        let data = try smartWithTransferStatusRequest().serializedData()
        #expect(data.count == 5)

        let smart = try GDI_Proto_Smart_Smart(serializedData: data)
        let first = try #require(handler.wrap(smart))
        #expect(first.dataOffset == 0)
        #expect(first.protobufDataLength == 3)
        #expect(first.totalProtobufLength == 5)
        #expect(first.messageBytes == Array(data.prefix(3)))
        #expect(first.isChunked)
    }

    @Test
    func wrapSendsSmallPayloadInOneMessage() throws {
        let handler = ProtobufMessageHandler()

        let data = try smartWithTransferStatusRequest().serializedData()
        let smart = try GDI_Proto_Smart_Smart(serializedData: data)
        let message = try #require(handler.wrap(smart))
        #expect(!message.isChunked)
        #expect(message.dataOffset == 0)
        #expect(message.protobufDataLength == message.totalProtobufLength)
        #expect(message.messageBytes == Array(data))
    }

    @Test
    func wrapReturnsNilForEmptyPayload() {
        let handler = ProtobufMessageHandler()
        // Android returns null for empty bytes; an empty Smart encodes to
        // zero bytes.
        #expect(handler.wrap(GDI_Proto_Smart_Smart()) == nil)
    }

    @Test
    func maxChunkSizeIsSetUnconditionallyFromMaxPacketSize() {
        let handler = ProtobufMessageHandler()
        #expect(handler.maxChunkSize == 375)

        handler.setMaxPacketSize(515)
        #expect(handler.maxChunkSize == 495)

        // FLAG-2 / AC-22: no > 20 guard — the value goes to zero or negative
        // exactly like Android.
        handler.setMaxPacketSize(20)
        #expect(handler.maxChunkSize == 0)
        handler.setMaxPacketSize(10)
        #expect(handler.maxChunkSize == -10)
    }

    @Test
    func okStatusSendsNextChunk() throws {
        let handler = ProtobufMessageHandler()
        handler.setMaxPacketSize(23) // maxChunkSize = 3
        let data = try smartWithTransferStatusRequest().serializedData()
        let smart = try GDI_Proto_Smart_Smart(serializedData: data)
        let first = try #require(handler.wrap(smart))

        let status = ProtobufStatusMessage(
            originalMessage: .protobufRequest,
            status: .ack,
            requestId: first.requestId,
            dataOffset: 0,
            chunkStatus: .kept,
            statusCode: .noError,
            sendOutgoing: false
        )
        let next = try #require(handler.handle(status) as? ProtobufMessage)
        #expect(next.requestId == first.requestId)
        #expect(next.garminMessage == GarminMessageId.protobufRequest)
        #expect(next.dataOffset == 3) // dataOffset + maxChunkSize
        #expect(next.totalProtobufLength == 5)
        #expect(next.messageBytes == Array(data[3..<5]))
    }

    @Test
    func fullyAcknowledgedFragmentIsRemoved() throws {
        let handler = ProtobufMessageHandler()
        handler.setMaxPacketSize(23) // maxChunkSize = 3
        let data = try smartWithTransferStatusRequest().serializedData()
        let smart = try GDI_Proto_Smart_Smart(serializedData: data)
        let first = try #require(handler.wrap(smart))

        // Acknowledge up to the last chunk: totalLength (5) <= dataOffset (3)
        // + maxChunkSize (3), so the fragment is removed.
        let finalStatus = ProtobufStatusMessage(
            originalMessage: .protobufRequest,
            status: .ack,
            requestId: first.requestId,
            dataOffset: 3,
            chunkStatus: .kept,
            statusCode: .noError,
            sendOutgoing: false
        )
        #expect(handler.handle(finalStatus) == nil)

        // A further status for the same request id finds no fragment.
        let furtherStatus = ProtobufStatusMessage(
            originalMessage: .protobufRequest,
            status: .ack,
            requestId: first.requestId,
            dataOffset: 0,
            chunkStatus: .kept,
            statusCode: .noError,
            sendOutgoing: false
        )
        #expect(handler.handle(furtherStatus) == nil)
    }

    @Test
    func nonOKStatusKeepsFragment() throws {
        let handler = ProtobufMessageHandler()
        handler.setMaxPacketSize(23) // maxChunkSize = 3
        let data = try smartWithTransferStatusRequest().serializedData()
        let smart = try GDI_Proto_Smart_Smart(serializedData: data)
        let first = try #require(handler.wrap(smart))

        // FLAG-3: a non-OK status produces no action and keeps the fragment.
        let nakStatus = ProtobufStatusMessage(
            originalMessage: .protobufRequest,
            status: .nak,
            requestId: first.requestId,
            dataOffset: 0,
            chunkStatus: .discarded,
            statusCode: .unknownRequestId,
            sendOutgoing: false
        )
        #expect(handler.handle(nakStatus) == nil)

        // The fragment is still there: an OK status sends the next chunk.
        let okStatus = ProtobufStatusMessage(
            originalMessage: .protobufRequest,
            status: .ack,
            requestId: first.requestId,
            dataOffset: 0,
            chunkStatus: .kept,
            statusCode: .noError,
            sendOutgoing: false
        )
        let next = try #require(handler.handle(okStatus) as? ProtobufMessage)
        #expect(next.dataOffset == 3)
    }

    // MARK: - Ack semantics (M6, AC-9)

    @Test
    func unparseablePayloadGetsDiscardedAck() throws {
        let handler = ProtobufMessageHandler()
        // 0x00 is an invalid protobuf field number: the payload cannot be
        // parsed as a Smart.
        let message = ProtobufMessage(
            garminMessage: .protobufResponse,
            requestId: 5,
            dataOffset: 0,
            totalProtobufLength: 2,
            messageBytes: [0x00, 0x00]
        )

        #expect(handler.handle(message) == nil)
        let ack = try #require(handler.ackOverride(for: message))
        #expect(ack.chunkStatus == .discarded)
        #expect(ack.statusCode == .unknownRequestId)
        #expect(ack.requestId == 5)
        #expect(ack.dataOffset == 0)
    }

    @Test
    func smartWithoutHandledServiceGetsDiscardedAck() throws {
        let handler = ProtobufMessageHandler()
        // An empty Smart parses but carries no handled service.
        let message = ProtobufMessage(
            garminMessage: .protobufResponse,
            requestId: 6,
            dataOffset: 0,
            totalProtobufLength: 0,
            messageBytes: []
        )

        #expect(handler.handle(message) == nil)
        let ack = try #require(handler.ackOverride(for: message))
        #expect(ack.chunkStatus == .discarded)
        #expect(ack.statusCode == .unknownRequestId)
    }

    @Test
    func processedSmartAcksKeptWithRequestId() throws {
        let handler = ProtobufMessageHandler()
        let message = try #require(incomingMessage(for: smartWithTransferStatusRequest()))

        // Android overrides a processed complete payload's ack to a protobuf
        // status ACK / KEPT / NO_ERROR carrying the watch's request id.
        let reply = handler.handle(message)
        let ack = try #require(handler.ackOverride(for: message))
        #expect(ack.chunkStatus == .kept)
        #expect(ack.statusCode == .noError)
        #expect(ack.requestId == message.requestId)
        #expect(ack.dataOffset == message.dataOffset)

        // The transfer status response rides a PROTOBUF_RESPONSE with the
        // watch's own request id, like Android's prepareProtobufResponse.
        let protobufReply = try #require(reply as? ProtobufMessage)
        #expect(protobufReply.garminMessage == .protobufResponse)
        #expect(protobufReply.requestId == message.requestId)
    }

    // MARK: - Robust reassembly (FLAG-6, AC-21)

    @Test
    func chunkForUnknownRequestIdIsDroppedWithoutCrashing() {
        let handler = ProtobufMessageHandler()
        let chunk = ProtobufMessage(
            garminMessage: .protobufResponse,
            requestId: 99,
            dataOffset: 10,
            totalProtobufLength: 100,
            messageBytes: [UInt8](repeating: 0x41, count: 10)
        )

        #expect(handler.handle(chunk) == nil)
        // A later chunk for the same unknown request id is dropped as well.
        let later = ProtobufMessage(
            garminMessage: .protobufResponse,
            requestId: 99,
            dataOffset: 20,
            totalProtobufLength: 100,
            messageBytes: [UInt8](repeating: 0x42, count: 10)
        )
        #expect(handler.handle(later) == nil)
    }

    @Test
    func outOfBoundsChunkIsDroppedAndNeverCompletes() throws {
        let handler = ProtobufMessageHandler()
        // The first chunk establishes a 10-byte reassembly with 2 bytes.
        let first = ProtobufMessage(
            garminMessage: .protobufResponse,
            requestId: 7,
            dataOffset: 0,
            totalProtobufLength: 10,
            messageBytes: [0x01, 0x02]
        )
        #expect(handler.handle(first) == nil)

        // A chunk beyond the expected total is dropped without crashing.
        let outOfBounds = ProtobufMessage(
            garminMessage: .protobufResponse,
            requestId: 7,
            dataOffset: 8,
            totalProtobufLength: 10,
            messageBytes: [0x03, 0x04, 0x05]
        )
        #expect(handler.handle(outOfBounds) == nil)

        // The remaining in-bounds chunk still completes the reassembly; the
        // payload is garbage, so the completed message gets the discarded ack.
        let rest = ProtobufMessage(
            garminMessage: .protobufResponse,
            requestId: 7,
            dataOffset: 2,
            totalProtobufLength: 10,
            messageBytes: (0x03...0x0A).map { UInt8($0) }
        )
        #expect(handler.handle(rest) == nil)
        #expect(handler.ackOverride(for: rest) != nil)
    }
}
