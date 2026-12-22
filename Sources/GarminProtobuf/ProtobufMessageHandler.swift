/*  Copyright (C) 2025-2026 José Rebelo, Thomas Kuehne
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

import Foundation
import GarminCore
import OSLog

/// Port of the protobuf slice of Gadgetbridge's `ProtocolBufferHandler`: a
/// ``MessageHandler`` that reassembles chunked `ProtobufMessage` payloads,
/// decodes the `GDI.Proto.Smart.Smart` wrapper and elaborates the enclosed
/// file-access service through ``FileSyncServiceHandler`` and the device
/// status service (remote battery level). The reply produced while handling
/// is returned as the follow-up message; outgoing requests are wrapped with
/// ``wrap(_:)`` so request ids stay unique across follow-ups and
/// service-initiated messages.
public final class ProtobufMessageHandler: MessageHandler {
    private let logger = SyncLogger(category: "protobuf")

    /// Called with each incoming file-access service before it is elaborated.
    public var onFileAccessService: ((GDI_Proto_FileAccess_Service) -> Void)?

    /// Called with the remote battery level reported by the watch.
    public var onBatteryLevel: ((Int) -> Void)?

    /// Forwards the watch's sync-button notification to the owner (M5); the
    /// owner starts the sync session without a battery status request.
    public var onSyncButtonPressed: (() -> Void)? {
        didSet {
            fileSyncHandler.onSyncButtonPressed = onSyncButtonPressed
        }
    }

    /// Sends a file-access service while elaborating an incoming message,
    /// before the incoming message's ack: the item-list continuation is a
    /// side-effect request on Android (`sendProtobufRequest("continue file
    /// list", …)` inside `handleItemListResponse`), not a returned reply.
    public var onContinueFileList: ((GDI_Proto_FileAccess_Service) -> Void)? {
        didSet {
            fileSyncHandler.onContinueFileList = onContinueFileList
        }
    }

    public private(set) var fileSyncHandler = FileSyncServiceHandler()

    /// Outgoing chunk size (M6). Set from the device-information max packet
    /// size as `maxPacketSize - 20` unconditionally (FLAG-2): a max packet
    /// size of 20 or less makes the chunk size zero or negative exactly like
    /// Android, whose chunk split then fails.
    public private(set) var maxChunkSize = 375

    private var incomingChunks: [UInt16: IncomingProtobufChunks] = [:]
    private var incomingChunksLastUpdate: [UInt16: Date] = [:]
    /// True while a chunked incoming protobuf payload (an item list page)
    /// is partially received. The watch rejects file transfer starts while
    /// such a transfer is in flight, so owners defer pulls and V2 starts.
    public var isReassembling: Bool {
        !incomingChunks.isEmpty
    }

    /// Drops chunked payloads that have received no chunk for longer than
    /// `idleFor` seconds: the watch aborts such transfers without notice,
    /// and keeping the partial entry would block the owner forever. Returns
    /// the request ids that were dropped.
    @discardableResult
    public func purgeStaleIncomingChunks(idleFor: TimeInterval = 30) -> [UInt16] {
        let cutoff = Date().addingTimeInterval(-idleFor)
        let stale = incomingChunksLastUpdate.compactMap { requestId, lastUpdate in
            lastUpdate < cutoff ? requestId : nil
        }
        for requestId in stale {
            incomingChunks.removeValue(forKey: requestId)
            incomingChunksLastUpdate.removeValue(forKey: requestId)
        }
        return stale
    }

    /// Outgoing fragments awaiting acknowledgement, keyed by request id
    /// (Android `chunkedFragmentsMap`). FLAG-3 (replicated): fragments are
    /// kept on non-OK statuses and are never cleaned on reset, so a watch
    /// that never acknowledges grows the map without bound.
    private var outgoingFragments: [UInt16: OutgoingProtobufFragment] = [:]
    private var nextRequestId: UInt16 = 1
    /// The ack override recorded while elaborating the current message
    /// (AC-9): an unprocessable incoming Smart is acked DISCARDED /
    /// UNKNOWN_REQUEST_ID instead of the default ack.
    private var ackOverride: (requestId: UInt16, dataOffset: UInt32, status: ProtobufStatusMessage)?

    public init() {}

    /// Applies the device-advertised max packet size: the chunk size becomes
    /// `maxPacketSize - 20`, applied unconditionally (FLAG-2, AC-22).
    public func setMaxPacketSize(_ maxPacketSize: Int) {
        // 20 = 18 bytes for the ProtobufMessage header + 2 bytes for the CRC.
        maxChunkSize = maxPacketSize - 20
    }

    /// The ack override recorded while elaborating `message`, if any. The
    /// owner queries it after the message handler chain runs and sends it
    /// instead of the message's default ack (AC-9).
    public func ackOverride(for message: ProtobufMessage) -> ProtobufStatusMessage? {
        guard
            let recorded = ackOverride,
            recorded.requestId == message.requestId,
            recorded.dataOffset == message.dataOffset else
        {
            return nil
        }
        return recorded.status
    }

    /// Drops reassembly and pagination state so the next file list request
    /// starts from the beginning instead of resuming a previous session.
    /// FLAG-3: the outgoing fragments are deliberately kept.
    public func resetPagination() {
        fileSyncHandler.resetPagination()
        incomingChunks = [:]
        incomingChunksLastUpdate = [:]
    }

    /// Replaces the file sync handler and drops buffered chunks.
    /// FLAG-3: the outgoing fragments are deliberately kept.
    public func reset() {
        fileSyncHandler = FileSyncServiceHandler()
        fileSyncHandler.onSyncButtonPressed = onSyncButtonPressed
        fileSyncHandler.onContinueFileList = onContinueFileList
        incomingChunks = [:]
        incomingChunksLastUpdate = [:]
    }

    public func handle(_ message: GFDIMessage) -> GFDIMessage? {
        ackOverride = nil
        if let statusMessage = message as? ProtobufStatusMessage {
            return processIncomingStatus(statusMessage)
        }
        guard let protobuf = message as? ProtobufMessage else { return nil }
        return processIncomingProtobuf(protobuf)
    }

    /// Wraps a file-access service in a `Smart` payload and a protobuf request
    /// message with a fresh request id, or nil when the payload cannot be
    /// encoded.
    public func wrap(_ service: GDI_Proto_FileAccess_Service) -> ProtobufMessage? {
        var smart = GDI_Proto_Smart_Smart()
        smart.fileAccessService = service
        return wrap(smart)
    }

    /// Wraps a `Smart` payload in a protobuf request message with a fresh
    /// request id, or nil when the payload cannot be encoded. Payloads larger
    /// than ``maxChunkSize`` are sent as a first chunk (dataOffset 0,
    /// protobufDataLength = maxChunkSize, totalProtobufLength = full count)
    /// with the remainder stored per request id, overwriting any existing
    /// entry for that id (Android `prepareProtobufMessage`, AC-7).
    public func wrap(_ smart: GDI_Proto_Smart_Smart) -> ProtobufMessage? {
        guard let data = try? smart.serializedData() else { return nil }
        return wrapBytes([UInt8](data), garminMessage: .protobufRequest)
    }

    /// Wraps a `Smart` payload in a protobuf RESPONSE that reuses the
    /// incoming request id, like Android's `prepareProtobufResponse`: the
    /// watch correlates the reply with its own request instead of treating
    /// it as an unsolicited new request.
    public func wrapResponse(_ smart: GDI_Proto_Smart_Smart, requestId: UInt16) -> ProtobufMessage? {
        guard let data = try? smart.serializedData() else { return nil }
        return wrapBytes([UInt8](data), garminMessage: .protobufResponse, requestId: requestId)
    }

    /// Builds a `Smart` payload requesting the remote battery status, port of
    /// `GarminSupport.requestBatteryUpdate`.
    public func requestBatteryStatus() -> GDI_Proto_Smart_Smart {
        var service = GDI_Proto_DeviceStatus_DeviceStatusService()
        service.remoteDeviceBatteryStatusRequest = GDI_Proto_DeviceStatus_RemoteDeviceBatteryStatusRequest()
        var smart = GDI_Proto_Smart_Smart()
        smart.deviceStatusService = service
        return smart
    }

    // MARK: - Outgoing

    private func wrapBytes(
        _ bytes: [UInt8],
        garminMessage: GarminMessageId,
        requestId: UInt16? = nil
    ) -> ProtobufMessage? {
        guard !bytes.isEmpty else { return nil }
        let requestId = requestId ?? nextRequestId
        if requestId >= nextRequestId {
            nextRequestId = requestId &+ 1
        }
        if bytes.count > maxChunkSize {
            // Store the whole payload; the remainder is sent as the watch
            // acknowledges each chunk. FLAG-2: with maxChunkSize <= 0 the
            // split below fails exactly like Android's subarray exception.
            outgoingFragments[requestId] = OutgoingProtobufFragment(bytes: bytes)
            return ProtobufMessage(
                garminMessage: garminMessage,
                requestId: requestId,
                dataOffset: 0,
                totalProtobufLength: UInt32(bytes.count),
                messageBytes: Array(bytes.prefix(maxChunkSize))
            )
        }
        return ProtobufMessage(
            garminMessage: garminMessage,
            requestId: requestId,
            dataOffset: 0,
            totalProtobufLength: UInt32(bytes.count),
            messageBytes: bytes
        )
    }

    // MARK: - Incoming

    private func processIncomingStatus(_ status: ProtobufStatusMessage) -> GFDIMessage? {
        // Android ignores non-OK statuses: the stored fragment is kept with
        // no action (FLAG-3).
        guard status.isOK else { return nil }
        guard let fragment = outgoingFragments[status.requestId] else { return nil }
        guard let originalMessage = status.originalMessage else { return nil }
        if fragment.totalLength <= Int(status.dataOffset) + maxChunkSize {
            // Fully acknowledged: the fragment is removed.
            outgoingFragments.removeValue(forKey: status.requestId)
            return nil
        }
        // Send the next chunk (Android `getNextChunk`): it starts at
        // dataOffset + maxChunkSize and carries the status message's
        // original message type.
        let start = Int(status.dataOffset) + maxChunkSize
        let length = min(maxChunkSize, fragment.bytes.count - start)
        return ProtobufMessage(
            garminMessage: originalMessage,
            requestId: status.requestId,
            dataOffset: UInt32(start),
            totalProtobufLength: UInt32(fragment.totalLength),
            messageBytes: Array(fragment.bytes[start..<(start + length)])
        )
    }

    private func processIncomingProtobuf(_ protobuf: ProtobufMessage) -> GFDIMessage? {
        switch reassembleProtobuf(protobuf) {
        case .incomplete:
            return nil
        case .complete(let bytes):
            return processCompletePayload(bytes, for: protobuf)
        }
    }

    /// Elaborates a reassembled complete payload. A payload that cannot be
    /// parsed as a `Smart`, or that carries no handled service, is
    /// unprocessable: the ack is overridden to DISCARDED / UNKNOWN_REQUEST_ID
    /// (AC-9). A processed payload keeps its default ack (generic ACK for
    /// complete messages, KEPT / NO_ERROR for chunks).
    private func processCompletePayload(_ bytes: [UInt8], for protobuf: ProtobufMessage) -> GFDIMessage? {
        if bytes.count <= 128 {
            logger.log(level: .default, "protobuf payload (requestId=\(protobuf.requestId)): \(Self.hex(bytes))")
        }
        guard let smart = parseSmart(bytes) else {
            logger.error(
                "protobuf: unparseable payload (\(bytes.count) bytes), acking DISCARDED: \(Self.hex(bytes.prefix(64)))"
            )
            setDiscardedAck(for: protobuf)
            return nil
        }
        var processed = false
        var reply: GDI_Proto_FileAccess_Service?
        if smart.hasDeviceStatusService {
            handleDeviceStatusService(smart.deviceStatusService)
            processed = true
        }
        if smart.hasFileAccessService {
            onFileAccessService?(smart.fileAccessService)
            let replies = fileSyncHandler.handle(smart.fileAccessService)
            processed = true
            reply = replies.first
        }
        guard processed else {
            logger.error("protobuf: no handled service in payload, acking DISCARDED")
            setDiscardedAck(for: protobuf)
            return nil
        }
        // Android overrides the ack of a processed complete payload to a
        // protobuf status (ACK / KEPT / NO_ERROR) carrying the watch's
        // request id, instead of the constructor's generic ack.
        setKeptAck(for: protobuf)
        guard let reply else { return nil }
        if reply.hasTransferStatusResponse {
            // The transfer status response is the one file-access reply that
            // rides Android's prepareProtobufResponse: same request id, type
            // PROTOBUF_RESPONSE. Everything else the handler returns today is
            // already routed through side-effect requests instead.
            var smart = GDI_Proto_Smart_Smart()
            smart.fileAccessService = reply
            return wrapResponse(smart, requestId: protobuf.requestId)
        }
        return wrap(reply)
    }

    private static func hex(_ bytes: some Sequence<UInt8>) -> String {
        bytes.map { String(format: "%02x", $0) }.joined()
    }

    /// Records the Android ack override for a processed complete payload:
    /// ACK / KEPT / NO_ERROR with the watch's request id and data offset.
    private func setKeptAck(for protobuf: ProtobufMessage) {
        setAckOverride(for: protobuf) { originalMessage in
            .acknowledgement(
                for: originalMessage,
                requestId: protobuf.requestId,
                dataOffset: protobuf.dataOffset
            )
        }
    }

    private func setDiscardedAck(for protobuf: ProtobufMessage) {
        setAckOverride(for: protobuf) { originalMessage in
            .discardedAcknowledgement(
                for: originalMessage,
                requestId: protobuf.requestId,
                dataOffset: protobuf.dataOffset
            )
        }
    }

    private func setAckOverride(
        for protobuf: ProtobufMessage,
        status: (GarminMessageId) -> ProtobufStatusMessage
    ) {
        guard let originalMessage = protobuf.garminMessage else { return }
        ackOverride = (
            requestId: protobuf.requestId,
            dataOffset: protobuf.dataOffset,
            status: status(originalMessage)
        )
    }

    private func handleDeviceStatusService(_ service: GDI_Proto_DeviceStatus_DeviceStatusService) {
        guard service.hasRemoteDeviceBatteryStatusResponse else { return }
        let response = service.remoteDeviceBatteryStatusResponse
        guard response.hasCurrentBatteryLevel else { return }
        onBatteryLevel?(Int(response.currentBatteryLevel))
    }

    /// Robust range-based reassembly (FLAG-6, kept robust): chunks with
    /// out-of-bounds or misaligned offsets never complete reassembly and are
    /// dropped without crashing, and a chunk for an unknown request id with a
    /// non-zero offset is dropped instead of dereferencing a null fragment
    /// like Android does. In-bounds chunks merge by declared offset, so the
    /// reassembled bytes always land at their correct positions.
    private func reassembleProtobuf(_ protobuf: ProtobufMessage) -> ReassemblyResult {
        if protobuf.isComplete {
            return .complete(protobuf.messageBytes)
        }
        if protobuf.dataOffset == 0 {
            // A new message beginning at offset 0 overwrites any existing
            // entry for the request id (Android stores new messages at 0).
            var chunks = IncomingProtobufChunks(expectedTotal: Int(protobuf.totalProtobufLength))
            chunks.addChunk(offset: protobuf.dataOffset, data: protobuf.messageBytes)
            if chunks.isComplete {
                incomingChunks.removeValue(forKey: protobuf.requestId)
                incomingChunksLastUpdate.removeValue(forKey: protobuf.requestId)
                return .complete(chunks.buffer)
            }
            incomingChunks[protobuf.requestId] = chunks
            incomingChunksLastUpdate[protobuf.requestId] = Date()
            return .incomplete
        }
        guard var chunks = incomingChunks[protobuf.requestId] else {
            // Unknown request id with a non-zero offset: dropped (FLAG-6).
            return .incomplete
        }
        chunks.addChunk(offset: protobuf.dataOffset, data: protobuf.messageBytes)
        guard chunks.isComplete else {
            incomingChunks[protobuf.requestId] = chunks
            incomingChunksLastUpdate[protobuf.requestId] = Date()
            return .incomplete
        }
        incomingChunks.removeValue(forKey: protobuf.requestId)
        incomingChunksLastUpdate.removeValue(forKey: protobuf.requestId)
        return .complete(chunks.buffer)
    }

    private func parseSmart(_ bytes: [UInt8]) -> GDI_Proto_Smart_Smart? {
        try? GDI_Proto_Smart_Smart(serializedData: Data(bytes))
    }
}

private enum ReassemblyResult {
    case incomplete
    case complete([UInt8])
}

/// Buffered chunks of an incoming chunked protobuf payload.
private struct IncomingProtobufChunks {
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

/// A full outgoing payload awaiting chunk acknowledgements.
private struct OutgoingProtobufFragment {
    let bytes: [UInt8]

    var totalLength: Int {
        bytes.count
    }
}
