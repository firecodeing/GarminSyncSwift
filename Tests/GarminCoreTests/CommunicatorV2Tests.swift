/*  Copyright (C) 2024-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Foundation
import Testing
@testable import GarminCore

private final class MockTransport: CommunicatorTransport {
    var written: [[UInt8]] = []
    private(set) var enabledNotifications: [UUID] = []

    func write(_ data: [UInt8]) {
        written.append(data)
    }

    func enableNotifications(for characteristic: UUID) {
        enabledNotifications.append(characteristic)
    }
}

private final class RecordingCallback: CommunicatorServiceCallback {
    private(set) var connectedWriter: ServiceWriter?
    private(set) var messages: [[UInt8]] = []
    private(set) var closeCount = 0
    private(set) var registrationFailures: [UInt8] = []

    func onConnect(_ writer: ServiceWriter) {
        connectedWriter = writer
    }

    func onMessage(_ value: [UInt8]) {
        messages.append(value)
    }

    func onClose() {
        closeCount += 1
    }

    func onRegistrationFailed(status: UInt8) {
        registrationFailures.append(status)
    }
}

@Suite("Communicator v2")
struct CommunicatorV2Tests {
    private let receive = UUID(uuidString: "6A4E2810-667B-11E3-949A-0800200C9A66")!
    private let transmit = UUID(uuidString: "6A4E2820-667B-11E3-949A-0800200C9A66")!
    private let clientIDBytes: [UInt8] = [0x02, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00]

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
        let transport = MockTransport()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        let started = communicator.start(discovered: DiscoveredMLCharacteristics(
            notifiable: [receive],
            writable: [transmit]
        ))
        #expect(started)
        #expect(communicator.receiveCharacteristic == receive)
        #expect(communicator.transmitCharacteristic == transmit)
        #expect(transport.enabledNotifications == [receive])
        #expect(transport.written == [HandleManagementMessage.closeAllServices()])
    }

    @Test
    func startReturnsFalseWithoutUsableCharacteristics() {
        let transport = MockTransport()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        let started = communicator.start(discovered: DiscoveredMLCharacteristics(
            notifiable: [UUID(uuidString: "6A4E2811-667B-11E3-949A-0800200C9A66")!],
            writable: []
        ))
        #expect(!started)
        #expect(transport.written.isEmpty)
        #expect(transport.enabledNotifications.isEmpty)
    }

    @Test
    func sendMessageBeforeRegistrationIsDropped() {
        let transport = MockTransport()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.sendMessage([0x01, 0x02])
        #expect(transport.written.isEmpty)
    }

    @Test
    func closeAllResponseRegistersGFDI() {
        let transport = MockTransport()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        transport.written.removeAll()
        let consumed = communicator.didReceive(from: receive, closeAllResponsePacket())
        #expect(consumed)
        #expect(transport.written == [HandleManagementMessage.registerService(.gfdi, reliable: false)])
    }

    @Test
    func foreignClientIDResponseIsIgnored() {
        let transport = MockTransport()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        transport.written.removeAll()
        let foreign = [0x00, HandleRequestType.closeAllResp.rawValue, 0x63, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00]
        communicator.didReceive(from: receive, foreign)
        #expect(transport.written.isEmpty)
    }

    @Test
    func gfdiRegistrationEnablesChunkedSending() {
        let transport = MockTransport()
        var received: [[UInt8]] = []
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { received.append($0) })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        communicator.didReceive(from: receive, registerResponsePacket(.gfdi, handle: 5))

        let message: [UInt8] = Array(0x00..<0x2d)
        communicator.sendMessage(message)

        let encoded = CobsCoDec.encode(message)
        let packets = transport.written.suffix(3)
        #expect(packets.allSatisfy { $0.first == 5 })
        let payloads = packets.map { Array($0.dropFirst()) }
        #expect(payloads.flatMap { $0 } == encoded)
        let fragmentSize = communicator.maxWriteSize - 1
        #expect(payloads.dropLast().allSatisfy { $0.count == fragmentSize })

        let peer = CommunicatorV2(transport: MockTransport(), onGFDIPacket: { received.append($0) })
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
        let transport = MockTransport()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        communicator.didReceive(from: receive, registerResponsePacket(.gfdi, handle: 3))
        communicator.updateMaxWriteSize(512)
        transport.written.removeAll()
        let message: [UInt8] = Array(0x00..<0xff)
        communicator.sendMessage(message)
        #expect(transport.written.count == 1)
        #expect(Array(transport.written[0].dropFirst()) == CobsCoDec.encode(message))
        #expect(transport.written[0].first == 3)
    }

    @Test
    func unexpectedGFDICloseTriggersReregistration() {
        let transport = MockTransport()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        communicator.didReceive(from: receive, registerResponsePacket(.gfdi, handle: 5))
        transport.written.removeAll()
        communicator.didReceive(from: receive, closeHandleResponsePacket(.gfdi, handle: 5))
        #expect(transport.written == [HandleManagementMessage.registerService(.gfdi, reliable: false)])
        communicator.sendMessage([0x01])
        #expect(transport.written.count == 1)
    }

    @Test
    func registrationWithoutCallbackClosesService() {
        let transport = MockTransport()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        transport.written.removeAll()
        communicator.didReceive(from: receive, registerResponsePacket(.echo, handle: 7))
        #expect(transport.written == [HandleManagementMessage.closeService(.echo, handle: 7)])
        communicator.didReceive(from: receive, [0x07, 0x01])
    }

    @Test
    func failedRegistrationIsIgnored() {
        let transport = MockTransport()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        transport.written.removeAll()
        communicator.didReceive(from: receive, registerResponsePacket(.gfdi, status: 1, handle: 5))
        #expect(transport.written.isEmpty)
    }

    @Test
    func failedRegistrationNotifiesParkedCallbackAndUnparksIt() {
        let transport = MockTransport()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        transport.written.removeAll()

        let callback = RecordingCallback()
        communicator.registerService(.realtimeFloors, callback: callback)
        transport.written.removeAll()
        communicator.didReceive(from: receive, registerResponsePacket(.realtimeFloors, status: 1, handle: 9))

        #expect(callback.registrationFailures == [1])
        #expect(callback.connectedWriter == nil)
        #expect(transport.written.isEmpty)

        // The callback was unparked: a later successful response for the same
        // service no longer routes to it and the service is closed instead.
        communicator.didReceive(from: receive, registerResponsePacket(.realtimeFloors, handle: 9))
        #expect(callback.connectedWriter == nil)
        #expect(callback.registrationFailures == [1])
        #expect(transport.written == [HandleManagementMessage.closeService(.realtimeFloors, handle: 9)])
    }

    @Test
    func dataFromOtherCharacteristicsIsIgnored() {
        let transport = MockTransport()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        let other = UUID(uuidString: "6A4E2811-667B-11E3-949A-0800200C9A66")!
        #expect(!communicator.didReceive(from: other, closeAllResponsePacket()))
        #expect(!communicator.didReceive(from: receive, []))
    }

    @Test
    func startTransferRegistersFirstFreeFileTransferService() throws {
        let transport = MockTransport()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        transport.written.removeAll()

        let callback = RecordingCallback()
        communicator.startTransfer(callback)
        #expect(transport.written == [HandleManagementMessage.registerService(.fileTransfer2, reliable: false)])

        communicator.didReceive(from: receive, registerResponsePacket(.fileTransfer2, handle: 9))
        let writer = try #require(callback.connectedWriter as? MlServiceWriter)
        #expect(writer.handle == 9)
        writer.write([0xaa])
        #expect(Array(transport.written.suffix(1)) == [[0x09, 0xaa]])
        communicator.didReceive(from: receive, [0x09, 0x55])
        #expect(callback.messages == [[0x55]])
    }

    @Test
    func closeAllResponseClosesCallbacksAndReregistersGFDI() {
        let transport = MockTransport()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        communicator.didReceive(from: receive, registerResponsePacket(.gfdi, handle: 5))
        let callback = RecordingCallback()
        communicator.startTransfer(callback)
        communicator.didReceive(from: receive, registerResponsePacket(.fileTransfer2, handle: 9))
        transport.written.removeAll()

        communicator.didReceive(from: receive, closeAllResponsePacket())

        #expect(callback.closeCount == 1)
        #expect(transport.written == [HandleManagementMessage.registerService(.gfdi, reliable: false)])
        communicator.sendMessage([0x01])
        #expect(transport.written.count == 1)
    }

    @Test
    func startTransferAllocatesNextFreeService() {
        let transport = MockTransport()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        transport.written.removeAll()

        communicator.startTransfer(RecordingCallback())
        communicator.startTransfer(RecordingCallback())

        #expect(transport.written == [
            HandleManagementMessage.registerService(.fileTransfer2, reliable: false),
            HandleManagementMessage.registerService(.fileTransfer4, reliable: false),
        ])
    }

    @Test
    func serviceWriterCloseClosesService() throws {
        let transport = MockTransport()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        let callback = RecordingCallback()
        communicator.startTransfer(callback)
        communicator.didReceive(from: receive, registerResponsePacket(.fileTransfer2, handle: 9))
        transport.written.removeAll()

        let writer = try #require(callback.connectedWriter as? MlServiceWriter)
        writer.close()
        #expect(transport.written == [HandleManagementMessage.closeService(.fileTransfer2, handle: 9)])
    }

    @Test
    func singleByteNotificationIsConsumedWithoutDispatch() {
        let transport = MockTransport()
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
        let transport = MockTransport()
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
        let transport = MockTransport()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        transport.written.removeAll()

        communicator.didReceive(from: receive, [0x00, HandleRequestType.unkResp.rawValue] + clientIDBytes)

        #expect(transport.written.isEmpty)
    }

    @Test
    func twoFramesInOneNotificationDeliverBothPackets() {
        let transport = MockTransport()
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
        let transport = MockTransport()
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
        let transport = MockTransport()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        for _ in 0..<CommunicatorService.fileTransferServices.count {
            communicator.startTransfer(RecordingCallback())
        }
        let callback = RecordingCallback()
        communicator.startTransfer(callback)
        #expect(callback.closeCount == 1)
        #expect(callback.connectedWriter == nil)
    }

    @Test
    func callbackAwareRegistrationRoutesPayloadsToCallback() {
        let transport = MockTransport()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        transport.written.removeAll()

        let callback = RecordingCallback()
        communicator.registerService(.realtimeHeartRate, callback: callback)
        #expect(transport.written == [HandleManagementMessage.registerService(.realtimeHeartRate, reliable: false)])
        transport.written.removeAll()

        communicator.didReceive(from: receive, registerResponsePacket(.realtimeHeartRate, handle: 7))
        #expect(transport.written.isEmpty)
        #expect(callback.connectedWriter != nil)

        communicator.didReceive(from: receive, [0x07, 0x01, 0x48, 0x3C])
        #expect(callback.messages == [[0x01, 0x48, 0x3C]])
    }

    @Test
    func callbackAwareRegistrationReceivesServiceClose() {
        let transport = MockTransport()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())

        let callback = RecordingCallback()
        communicator.registerService(.realtimeSteps, callback: callback)
        communicator.didReceive(from: receive, registerResponsePacket(.realtimeSteps, handle: 8))
        transport.written.removeAll()

        communicator.didReceive(from: receive, closeHandleResponsePacket(.realtimeSteps, handle: 8))

        #expect(callback.closeCount == 1)
        #expect(transport.written.isEmpty)
    }

    @Test
    func callbackAwareRegistrationSurvivesCloseAll() {
        let transport = MockTransport()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())

        let callback = RecordingCallback()
        communicator.registerService(.realtimeCalories, callback: callback)
        communicator.didReceive(from: receive, registerResponsePacket(.realtimeCalories, handle: 9))

        communicator.didReceive(from: receive, closeAllResponsePacket())

        #expect(callback.closeCount == 1)
    }
}
