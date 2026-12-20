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

/// Port of the protobuf slice of Gadgetbridge's `ProtocolBufferHandler`: a
/// ``MessageHandler`` that reassembles chunked `ProtobufMessage` payloads,
/// decodes the `GDI.Proto.Smart.Smart` wrapper and elaborates the enclosed
/// file-access service through ``FileSyncServiceHandler`` and the device
/// status service (remote battery level). The reply produced while handling
/// is returned as the follow-up message; outgoing requests are wrapped with
/// ``wrap(_:)`` so request ids stay unique across follow-ups and
/// service-initiated messages.
public final class ProtobufMessageHandler: MessageHandler {
    /// Called with each incoming file-access service before it is elaborated.
    public var onFileAccessService: ((GDI_Proto_FileAccess_Service) -> Void)?

    /// Called with the remote battery level reported by the watch.
    public var onBatteryLevel: ((Int) -> Void)?

    public var fileSyncHandler = FileSyncServiceHandler()

    private var incomingChunks: [UInt16: IncomingProtobufChunks] = [:]
    private var nextRequestId: UInt16 = 1

    public init() {}

    /// Drops reassembly and pagination state so the next file list request
    /// starts from the beginning instead of resuming a previous session.
    public func resetPagination() {
        fileSyncHandler.resetPagination()
        incomingChunks = [:]
    }

    /// Replaces the file sync handler and drops buffered chunks.
    public func reset() {
        fileSyncHandler = FileSyncServiceHandler()
        incomingChunks = [:]
    }

    public func handle(_ message: GFDIMessage) -> GFDIMessage? {
        guard let protobuf = message as? ProtobufMessage else { return nil }
        guard let smart = reassembleProtobuf(protobuf) else { return nil }
        if smart.hasDeviceStatusService {
            handleDeviceStatusService(smart.deviceStatusService)
            return nil
        }
        guard smart.hasFileAccessService else { return nil }
        let service = smart.fileAccessService
        onFileAccessService?(service)
        guard let reply = fileSyncHandler.handle(service).first else { return nil }
        return wrap(reply)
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
    /// request id, or nil when the payload cannot be encoded.
    public func wrap(_ smart: GDI_Proto_Smart_Smart) -> ProtobufMessage? {
        guard let data = try? smart.serializedData() else { return nil }
        let message = ProtobufMessage(
            garminMessage: .protobufRequest,
            requestId: nextRequestId,
            dataOffset: 0,
            totalProtobufLength: UInt32(data.count),
            messageBytes: [UInt8](data)
        )
        nextRequestId &+= 1
        return message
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

    private func handleDeviceStatusService(_ service: GDI_Proto_DeviceStatus_DeviceStatusService) {
        guard service.hasRemoteDeviceBatteryStatusResponse else { return }
        let response = service.remoteDeviceBatteryStatusResponse
        guard response.hasCurrentBatteryLevel else { return }
        onBatteryLevel?(Int(response.currentBatteryLevel))
    }

    private func reassembleProtobuf(_ protobuf: ProtobufMessage) -> GDI_Proto_Smart_Smart? {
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

    private func parseSmart(_ bytes: [UInt8]) -> GDI_Proto_Smart_Smart? {
        try? GDI_Proto_Smart_Smart(serializedData: Data(bytes))
    }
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
