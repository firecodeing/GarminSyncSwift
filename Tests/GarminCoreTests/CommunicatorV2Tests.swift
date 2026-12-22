/*  Copyright (C) 2024-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Foundation
import Testing
@testable import GarminCore

@Suite("Communicator v2")
struct CommunicatorV2Tests {
    private let receive = UUID(uuidString: "6A4E2810-667B-11E3-949A-0800200C9A66")!
    private let transmit = UUID(uuidString: "6A4E2820-667B-11E3-949A-0800200C9A66")!
    private let clientIDBytes: [UInt8] = [0x02, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00]

    /// Register response with the trailing reliable byte: the watch echoes the
    /// MLR mode it established for the handle.
    private func reliableRegisterResponsePacket(_ service: CommunicatorService, handle: UInt8) -> [UInt8] {
        var writer = MessageWriter()
        writer.writeByte(HandleRequestType.registerMLResp.rawValue)
        writer.writeLong(HandleManagementMessage.clientID)
        writer.writeShort(service.rawValue)
        writer.writeByte(0)
        writer.writeByte(handle)
        writer.writeByte(1)
        return [0x00] + writer.bytes
    }

    private func registerResponsePacket(_ service: CommunicatorService, status: UInt8 = 0, handle: UInt8) -> [UInt8] {
        var writer = MessageWriter()
        writer.writeByte(HandleRequestType.registerMLResp.rawValue)
        writer.writeLong(HandleManagementMessage.clientID)
        writer.writeShort(service.rawValue)
        writer.writeByte(status)
        writer.writeByte(handle)
        return [0x00] + writer.bytes
    }

    private func closeHandleResponsePacket(
        _ service: CommunicatorService,
        handle: UInt8,
        status: UInt8 = 0
    ) -> [UInt8] {
        var writer = MessageWriter()
        writer.writeByte(HandleRequestType.closeHandleResp.rawValue)
        writer.writeLong(HandleManagementMessage.clientID)
        writer.writeShort(service.rawValue)
        writer.writeByte(handle)
        writer.writeByte(status)
        return [0x00] + writer.bytes
    }

    private func closeAllResponsePacket() -> [UInt8] {
        [0x00, HandleRequestType.closeAllResp.rawValue] + clientIDBytes
    }

    @Test
    func startSelectsPairAndSendsCloseAll() {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        let started = communicator.start(discovered: DiscoveredMLCharacteristics(
            notifiable: [receive],
            writable: [transmit]
        ))
        #expect(started)
        #expect(communicator.receiveCharacteristic == receive)
        #expect(communicator.transmitCharacteristic == transmit)
        #expect(transport.enableNotificationsForCharacteristicUUIDVoidReceivedInvocations == [receive])
        #expect(transport.writeDataUInt8VoidReceivedInvocations == [HandleManagementMessage.closeAllServices()])
    }

    @Test
    func startReturnsFalseWithoutUsableCharacteristics() {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        let started = communicator.start(discovered: DiscoveredMLCharacteristics(
            notifiable: [UUID(uuidString: "6A4E2811-667B-11E3-949A-0800200C9A66")!],
            writable: []
        ))
        #expect(!started)
        #expect(transport.writeDataUInt8VoidReceivedInvocations.isEmpty)
        #expect(transport.enableNotificationsForCharacteristicUUIDVoidReceivedInvocations.isEmpty)
    }

    @Test
    func sendMessageBeforeRegistrationIsDropped() {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.sendMessage([0x01, 0x02])
        #expect(transport.writeDataUInt8VoidReceivedInvocations.isEmpty)
    }

    @Test
    func closeAllResponseRegistersGFDI() {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()
        let consumed = communicator.didReceive(from: receive, closeAllResponsePacket())
        #expect(consumed)
        #expect(transport.writeDataUInt8VoidReceivedInvocations == [HandleManagementMessage.registerService(
            .gfdi,
            reliable: true
        )])
    }

    @Test
    func foreignClientIDResponseIsIgnored() {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()
        let foreign = [0x00, HandleRequestType.closeAllResp.rawValue, 0x63, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00]
        communicator.didReceive(from: receive, foreign)
        #expect(transport.writeDataUInt8VoidReceivedInvocations.isEmpty)
    }

    @Test
    func gfdiRegistrationEnablesChunkedSending() {
        let transport = CommunicatorTransportMock()
        var received: [[UInt8]] = []
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { received.append($0) })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        communicator.didReceive(from: receive, registerResponsePacket(.gfdi, handle: 5))

        let message: [UInt8] = Array(0x00..<0x2d)
        communicator.sendMessage(message)

        let encoded = CobsCoDec.encode(message)
        let packets = transport.writeDataUInt8VoidReceivedInvocations.suffix(3)
        #expect(packets.allSatisfy { $0.first == 5 })
        let payloads = packets.map { Array($0.dropFirst()) }
        #expect(payloads.flatMap { $0 } == encoded)
        let fragmentSize = communicator.maxWriteSize - 1
        #expect(payloads.dropLast().allSatisfy { $0.count == fragmentSize })

        let peer = CommunicatorV2(transport: CommunicatorTransportMock(), onGFDIPacket: { received.append($0) })
        peer.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        peer.didReceive(from: receive, closeAllResponsePacket())
        peer.didReceive(from: receive, registerResponsePacket(.gfdi, handle: 5))
        for packet in packets {
            peer.didReceive(from: receive, packet)
        }
        #expect(received == [message])
    }

    @Test
    func largeMaxWriteSizeSendsSinglePacket() {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        communicator.didReceive(from: receive, registerResponsePacket(.gfdi, handle: 3))
        communicator.updateMaxWriteSize(512)
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()
        let message: [UInt8] = Array(0x00..<0xff)
        communicator.sendMessage(message)
        #expect(transport.writeDataUInt8VoidReceivedInvocations.count == 1)
        #expect(Array(transport.writeDataUInt8VoidReceivedInvocations[0].dropFirst()) == CobsCoDec.encode(message))
        #expect(transport.writeDataUInt8VoidReceivedInvocations[0].first == 3)
    }

    @Test
    func unexpectedGFDICloseTriggersReregistration() {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        communicator.didReceive(from: receive, registerResponsePacket(.gfdi, handle: 5))
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()
        communicator.didReceive(from: receive, closeHandleResponsePacket(.gfdi, handle: 5))
        #expect(transport.writeDataUInt8VoidReceivedInvocations == [HandleManagementMessage.registerService(
            .gfdi,
            reliable: true
        )])
        communicator.sendMessage([0x01])
        #expect(transport.writeDataUInt8VoidReceivedInvocations.count == 1)
    }

    @Test
    func registrationWithoutCallbackClosesService() {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()
        communicator.didReceive(from: receive, registerResponsePacket(.echo, handle: 7))
        #expect(transport.writeDataUInt8VoidReceivedInvocations == [HandleManagementMessage.closeService(
            .echo,
            handle: 7
        )])
        communicator.didReceive(from: receive, [0x07, 0x01])
    }

    @Test
    func failedRegistrationIsIgnored() {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()
        communicator.didReceive(from: receive, registerResponsePacket(.gfdi, status: 1, handle: 5))
        #expect(transport.writeDataUInt8VoidReceivedInvocations.isEmpty)
    }

    @Test
    func failedRegistrationNotifiesParkedCallbackAndUnparksIt() {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()

        let callback = CommunicatorServiceCallbackMock()
        communicator.registerService(.realtimeFloors, callback: callback)
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()
        communicator.didReceive(from: receive, registerResponsePacket(.realtimeFloors, status: 1, handle: 9))

        #expect(callback.onRegistrationFailedStatusUInt8VoidReceivedInvocations == [1])
        #expect(callback.onConnectWriterServiceWriterVoidReceivedWriter == nil)
        #expect(transport.writeDataUInt8VoidReceivedInvocations.isEmpty)

        // The callback was unparked: a later successful response for the same
        // service no longer routes to it and the service is closed instead.
        communicator.didReceive(from: receive, registerResponsePacket(.realtimeFloors, handle: 9))
        #expect(callback.onConnectWriterServiceWriterVoidReceivedWriter == nil)
        #expect(callback.onRegistrationFailedStatusUInt8VoidReceivedInvocations == [1])
        #expect(transport.writeDataUInt8VoidReceivedInvocations == [HandleManagementMessage.closeService(
            .realtimeFloors,
            handle: 9
        )])
    }

    @Test
    func dataFromOtherCharacteristicsIsIgnored() {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        let other = UUID(uuidString: "6A4E2811-667B-11E3-949A-0800200C9A66")!
        #expect(!communicator.didReceive(from: other, closeAllResponsePacket()))
        #expect(!communicator.didReceive(from: receive, []))
    }

    @Test
    func startTransferRegistersFirstFreeFileTransferService() throws {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()

        let callback = CommunicatorServiceCallbackMock()
        communicator.startTransfer(callback)
        #expect(transport.writeDataUInt8VoidReceivedInvocations == [HandleManagementMessage.registerService(
            .fileTransfer2,
            reliable: true
        )])

        communicator.didReceive(from: receive, registerResponsePacket(.fileTransfer2, handle: 9))
        let writer = try #require(callback.onConnectWriterServiceWriterVoidReceivedWriter as? MlServiceWriter)
        #expect(writer.handle == 9)
        writer.write([0xaa])
        #expect(Array(transport.writeDataUInt8VoidReceivedInvocations.suffix(1)) == [[0x09, 0xaa]])
        communicator.didReceive(from: receive, [0x09, 0x55])
        #expect(callback.onMessageValueUInt8VoidReceivedInvocations == [[0x55]])
    }

    @Test
    func closeAllResponseClosesCallbacksAndReregistersGFDI() {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        communicator.didReceive(from: receive, registerResponsePacket(.gfdi, handle: 5))
        let callback = CommunicatorServiceCallbackMock()
        communicator.startTransfer(callback)
        communicator.didReceive(from: receive, registerResponsePacket(.fileTransfer2, handle: 9))
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()

        communicator.didReceive(from: receive, closeAllResponsePacket())

        #expect(callback.onCloseVoidCallsCount == 1)
        #expect(transport.writeDataUInt8VoidReceivedInvocations == [HandleManagementMessage.registerService(
            .gfdi,
            reliable: true
        )])
        communicator.sendMessage([0x01])
        #expect(transport.writeDataUInt8VoidReceivedInvocations.count == 1)
    }

    @Test
    func startTransferAllocatesNextFreeService() {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()

        communicator.startTransfer(CommunicatorServiceCallbackMock())
        communicator.startTransfer(CommunicatorServiceCallbackMock())

        #expect(transport.writeDataUInt8VoidReceivedInvocations == [
            HandleManagementMessage.registerService(.fileTransfer2, reliable: true),
            HandleManagementMessage.registerService(.fileTransfer4, reliable: true),
        ])
    }

    @Test
    func serviceWriterCloseClosesService() throws {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        let callback = CommunicatorServiceCallbackMock()
        communicator.startTransfer(callback)
        communicator.didReceive(from: receive, registerResponsePacket(.fileTransfer2, handle: 9))
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()

        let writer = try #require(callback.onConnectWriterServiceWriterVoidReceivedWriter as? MlServiceWriter)
        writer.close()
        #expect(transport.writeDataUInt8VoidReceivedInvocations == [HandleManagementMessage.closeService(
            .fileTransfer2,
            handle: 9
        )])
    }

    @Test
    func singleByteNotificationIsConsumedWithoutDispatch() {
        let transport = CommunicatorTransportMock()
        var received: [[UInt8]] = []
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { received.append($0) })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        communicator.didReceive(from: receive, registerResponsePacket(.gfdi, handle: 5))

        #expect(communicator.didReceive(from: receive, [0x05]))
        #expect(received.isEmpty)
    }

    @Test
    func unknownHandleIsIgnored() {
        let transport = CommunicatorTransportMock()
        var received: [[UInt8]] = []
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { received.append($0) })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        communicator.didReceive(from: receive, registerResponsePacket(.gfdi, handle: 5))

        #expect(communicator.didReceive(from: receive, [0x42, 0x01, 0x02]))
        #expect(received.isEmpty)
    }

    @Test
    func unknownResponseDoesNotChangeState() {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()

        communicator.didReceive(from: receive, [0x00, HandleRequestType.unkResp.rawValue] + clientIDBytes)

        #expect(transport.writeDataUInt8VoidReceivedInvocations.isEmpty)
    }

    @Test
    func twoFramesInOneNotificationDeliverBothPackets() {
        let transport = CommunicatorTransportMock()
        var received: [[UInt8]] = []
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { received.append($0) })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        communicator.didReceive(from: receive, registerResponsePacket(.gfdi, handle: 5))

        let first: [UInt8] = [0x01, 0x02, 0x03]
        let second: [UInt8] = [0x04, 0x05]
        let payload = [0x05] + CobsCoDec.encode(first) + CobsCoDec.encode(second)
        #expect(communicator.didReceive(from: receive, payload))
        #expect(received == [first, second])
    }

    @Test
    func updateMaxWriteSizeIgnoresInvalidValues() {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.updateMaxWriteSize(1)
        #expect(communicator.maxWriteSize == 20)
        communicator.updateMaxWriteSize(0)
        #expect(communicator.maxWriteSize == 20)
        communicator.updateMaxWriteSize(512)
        #expect(communicator.maxWriteSize == 512)
    }

    @Test
    func startTransferClosesCallbackWhenNoServiceAvailable() {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        for _ in 0..<CommunicatorService.fileTransferServices.count {
            communicator.startTransfer(CommunicatorServiceCallbackMock())
        }
        let callback = CommunicatorServiceCallbackMock()
        communicator.startTransfer(callback)
        #expect(callback.onCloseVoidCallsCount == 1)
        #expect(callback.onConnectWriterServiceWriterVoidReceivedWriter == nil)
    }

    @Test
    func callbackAwareRegistrationRoutesPayloadsToCallback() {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()

        let callback = CommunicatorServiceCallbackMock()
        communicator.registerService(.realtimeHeartRate, callback: callback)
        // Realtime services register as plain ML (Android passes reliable=false).
        #expect(transport.writeDataUInt8VoidReceivedInvocations == [HandleManagementMessage.registerService(
            .realtimeHeartRate,
            reliable: false
        )])
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()

        communicator.didReceive(from: receive, registerResponsePacket(.realtimeHeartRate, handle: 7))
        #expect(transport.writeDataUInt8VoidReceivedInvocations.isEmpty)
        #expect(callback.onConnectWriterServiceWriterVoidReceivedWriter != nil)

        communicator.didReceive(from: receive, [0x07, 0x01, 0x48, 0x3C])
        #expect(callback.onMessageValueUInt8VoidReceivedInvocations == [[0x01, 0x48, 0x3C]])
    }

    @Test
    func callbackAwareRegistrationReceivesServiceClose() {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())

        let callback = CommunicatorServiceCallbackMock()
        communicator.registerService(.realtimeSteps, callback: callback)
        communicator.didReceive(from: receive, registerResponsePacket(.realtimeSteps, handle: 8))
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()

        communicator.didReceive(from: receive, closeHandleResponsePacket(.realtimeSteps, handle: 8))

        #expect(callback.onCloseVoidCallsCount == 1)
        #expect(transport.writeDataUInt8VoidReceivedInvocations.isEmpty)
    }

    @Test
    func callbackAwareRegistrationSurvivesCloseAll() {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())

        let callback = CommunicatorServiceCallbackMock()
        communicator.registerService(.realtimeCalories, callback: callback)
        communicator.didReceive(from: receive, registerResponsePacket(.realtimeCalories, handle: 9))

        communicator.didReceive(from: receive, closeAllResponsePacket())

        #expect(callback.onCloseVoidCallsCount == 1)
    }

    /// Replicates Gadgetbridge's CommunicatorV2Test
    /// shortGfdiRegisterResponseRoutesOutgoingMessages with the exact vector
    /// captured on a Forerunner 235: a 14-byte register response without the
    /// reliable flag routes outgoing GFDI messages with the service handle
    /// byte plus COBS encoding.
    @Test
    func gadgetbridgeCapturedShortRegisterResponseRoutesOutgoingMessages() {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        // Forerunner 235 capture from Gadgetbridge's CommunicatorV2Test:
        // handle 0, registerMLResp (1), clientID 2, service GFDI (1),
        // status 0, handle 2, no reliable byte.
        communicator.didReceive(
            from: receive,
            [0x00, 0x01, 0x02, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x02]
        )
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()

        communicator.sendMessage([1, 2, 3])

        let written = transport.writeDataUInt8VoidReceivedInvocations
        #expect(written.count == 1)
        #expect(written.first == [0x02] + CobsCoDec.encode([1, 2, 3]))
    }
}

// MARK: - Reliable (MLR) service registration

extension CommunicatorV2Tests {
    @Test
    func reliableRegistrationWrapsWriterAndRoutesMlrPackets() {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()

        let callback = CommunicatorServiceCallbackMock()
        communicator.registerService(.fileTransfer2, reliable: true, callback: callback)
        // The handle the watch assigns carries the MLR flag set in its high
        // bits, matching the packet dispatch key.
        communicator.didReceive(from: receive, reliableRegisterResponsePacket(.fileTransfer2, handle: 0x82))
        #expect(callback.onConnectWriterServiceWriterVoidReceivedWriter != nil)
        let writer = callback.onConnectWriterServiceWriterVoidReceivedWriter

        transport.writeDataUInt8VoidReceivedInvocations.removeAll()
        writer?.write([0x01, 0x02])

        // The write is MLR-framed: handle 2 << 4 | flag, seq 0.
        #expect(
            transport.writeDataUInt8VoidReceivedInvocations == [[0xA0, 0x00, 0x01, 0x02]]
        )

        // An incoming MLR packet on that handle reaches the service callback
        // with the header stripped.
        communicator.didReceive(from: receive, [0xA0, 0x00, 0xAA, 0xBB])
        #expect(callback.onMessageValueUInt8VoidReceivedInvocations == [[0xAA, 0xBB]])

        // A close handle response closes the reliable communicator with the
        // callback.
        communicator.didReceive(from: receive, closeHandleResponsePacket(.fileTransfer2, handle: 0x82))
        #expect(callback.onCloseVoidCalled)
    }
}
