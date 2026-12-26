/*  Copyright (C) 2024-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Testing
@testable import GarminCore

@Suite("Handle management messages")
struct HandleManagementMessageTests {
    private let clientIDBytes: [UInt8] = [0x02, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00]

    @Test
    func closeAllServicesPacket() {
        // Gadgetbridge CommunicatorV2 allocates 13 bytes: the 12 meaningful
        // bytes plus a trailing zero pad byte, verified against the Java
        // source (ByteBuffer.allocate(13) with 12 bytes written).
        #expect(
            HandleManagementMessage.closeAllServices()
                == [0x00, 0x05] + clientIDBytes + [0x00, 0x00, 0x00]
        )
        #expect(HandleManagementMessage.closeAllServices().count == 13)
    }

    @Test
    func registerServicePacket() {
        #expect(
            HandleManagementMessage.registerService(.gfdi, reliable: false)
                == [0x00, 0x00] + clientIDBytes + [0x01, 0x00, 0x00]
        )
        #expect(
            HandleManagementMessage.registerService(.gfdi, reliable: true)
                == [0x00, 0x00] + clientIDBytes + [0x01, 0x00, 0x02]
        )
        #expect(
            HandleManagementMessage.registerService(.fileTransferA, reliable: false)
                == [0x00, 0x00] + clientIDBytes + [0x18, 0xa0, 0x00]
        )
    }

    @Test
    func closeServicePacket() {
        #expect(
            HandleManagementMessage.closeService(.gfdi, handle: 7)
                == [0x00, 0x02] + clientIDBytes + [0x01, 0x00, 0x07]
        )
    }

    @Test
    func parsesRegisterResponse() throws {
        let payload: [UInt8] = [0x01] + clientIDBytes + [0x01, 0x00, 0x00, 0x09, 0x00]
        let response = try HandleManagementMessage.parse(payload)
        #expect(response == .registerResponse(service: .gfdi, status: 0, handle: 9, reliable: false))
    }

    @Test
    func parsesRegisterResponseWithReliableByte() throws {
        let payload: [UInt8] = [0x01] + clientIDBytes + [0x01, 0x00, 0x00, 0x09, 0x02]
        let response = try HandleManagementMessage.parse(payload)
        #expect(response == .registerResponse(service: .gfdi, status: 0, handle: 9, reliable: true))
    }

    @Test
    func parsesCloseHandleResponse() throws {
        let payload: [UInt8] = [0x03] + clientIDBytes + [0x01, 0x00, 0x09, 0x00]
        let response = try HandleManagementMessage.parse(payload)
        #expect(response == .closeHandleResponse(service: .gfdi, handle: 9, status: 0))
    }

    @Test
    func parsesCloseAllResponse() throws {
        let response = try HandleManagementMessage.parse([0x06] + clientIDBytes)
        #expect(response == .closeAllResponse)
    }

    @Test
    func parsesUnknownResponse() throws {
        let response = try HandleManagementMessage.parse([0x08] + clientIDBytes)
        #expect(response == .unknownResponse)
    }

    @Test
    func parsesRequestEcho() throws {
        let response = try HandleManagementMessage.parse([0x00] + clientIDBytes + [0x01, 0x00, 0x00])
        #expect(response == .request(.registerMLReq))
    }

    @Test
    func foreignClientIDIsRejected() {
        #expect {
            try HandleManagementMessage.parse([0x06, 0x63, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00])
        } throws: { error in
            error as? HandleManagementError == .unknownClientID(0x63)
        }
    }

    @Test
    func unknownRequestTypeIsRejected() {
        #expect {
            try HandleManagementMessage.parse([0x63] + clientIDBytes)
        } throws: { error in
            error as? HandleManagementError == .unknownRequestType(0x63)
        }
    }

    @Test
    func truncatedMessageIsRejected() {
        #expect {
            try HandleManagementMessage.parse([0x01] + clientIDBytes)
        } throws: { error in
            error as? MessageBufferError == .outOfBounds
        }
    }

    @Test
    func unknownServiceCodeIsRejected() {
        #expect {
            try HandleManagementMessage.parse([0x01] + clientIDBytes + [0xff, 0xff, 0x00, 0x01])
        } throws: { error in
            error as? HandleManagementError == .unknownServiceCode(0xffff)
        }
    }
}
