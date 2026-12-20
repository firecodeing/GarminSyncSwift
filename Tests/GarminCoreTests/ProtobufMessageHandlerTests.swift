/*  Copyright (C) 2025-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Foundation
import GarminCore
import GarminProtobuf
import Testing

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
        handler.onFileAccessService = { _ in notified = true }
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
        #expect(handler.fileSyncHandler.syncButtonPressed)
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
        let first = try #require(handler.wrap(GDI_Proto_Smart_Smart()))
        let second = try #require(handler.wrap(GDI_Proto_Smart_Smart()))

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
}
