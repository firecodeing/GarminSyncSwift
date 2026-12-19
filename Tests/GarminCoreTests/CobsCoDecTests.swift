/*  Copyright (C) 2024-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge's
 CobsCoDecTest (GNU Affero General Public License version 3). */

import Testing
@testable import GarminCore

@Suite("COBS codec")
struct CobsCoDecTests {
    private func bytes(_ hex: String) -> [UInt8] {
        var data = [UInt8]()
        data.reserveCapacity(hex.count / 2)
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            guard let byte = UInt8(hex[index..<next], radix: 16) else {
                preconditionFailure("invalid hex byte at offset \(index)")
            }
            data.append(byte)
            index = next
        }
        return data
    }

    @Test
    func decodesFrameSpanningMultipleDeliveries() {
        let codec = CobsCoDec()
        codec.receivedBytes(bytes("00022C04A0139623310F684C1BCA840508020B"))
        #expect(codec.retrieveMessage() == nil)
        codec.receivedBytes(bytes("496E7374696E637420325308496E7374696E63"))
        #expect(codec.retrieveMessage() == nil)
        codec.receivedBytes(bytes("74023253010304B800"))
        #expect(codec.retrieveMessage() == bytes(
            "2C00A0139600310F684C1BCA840508020B496E7374696E637420325308496E7374696E6374023253000004B8"
        ))
    }

    @Test
    func decodesFrameWithSingleByteDeliveredFirst() {
        let codec = CobsCoDec()
        codec.receivedBytes(bytes("00"))
        #expect(codec.retrieveMessage() == nil)
        codec.receivedBytes(bytes("022C04A0139623310F684C1BCA840508020B"))
        #expect(codec.retrieveMessage() == nil)
        codec.receivedBytes(bytes("496E7374696E637420325308496E7374696E63"))
        #expect(codec.retrieveMessage() == nil)
        codec.receivedBytes(bytes("74023253010304B800"))
        #expect(codec.retrieveMessage() == bytes(
            "2C00A0139600310F684C1BCA840508020B496E7374696E637420325308496E7374696E6374023253000004B8"
        ))
    }

    @Test
    func decodesFrameWithSingleByteDeliveredLast() {
        let codec = CobsCoDec()
        codec.receivedBytes(bytes("00022C04A0139623310F684C1BCA840508020B"))
        #expect(codec.retrieveMessage() == nil)
        codec.receivedBytes(bytes("496E7374696E637420325308496E7374696E63"))
        #expect(codec.retrieveMessage() == nil)
        codec.receivedBytes(bytes("74023253010304B8"))
        #expect(codec.retrieveMessage() == nil)
        codec.receivedBytes(bytes("00"))
        #expect(codec.retrieveMessage() == bytes(
            "2C00A0139600310F684C1BCA840508020B496E7374696E637420325308496E7374696E6374023253000004B8"
        ))
    }

    @Test
    func decodesCapturedFrame() {
        let codec = CobsCoDec()
        codec.receivedBytes(bytes(
            "00022b058813a013029623ffffffffffffa71fffff046c61726a07756e6b6e6f776e0758512d4343373201f9cf00"
        ))
        #expect(codec.retrieveMessage() == bytes(
            "2b008813a013009600ffffffffffffa71fffff046c61726a07756e6b6e6f776e0758512d4343373201f9cf"
        ))
    }

    @Test
    func encodesCapturedFrameWithLeadingZeroBlock() {
        let result = CobsCoDec.encode(bytes(
            "022b058813a013029623ffffffffffffa71fffff046c61726a07756e6b6e6f776e0758512d4343373201f9cf00"
        ))
        #expect(result == bytes(
            "002d022b058813a013029623ffffffffffffa71fffff046c61726a07756e6b6e6f776e0758512d4343373201f9cf0100"
        ))
    }

    @Test
    func encodesCapturedFrame() {
        #expect(CobsCoDec.encode(bytes(
            "2C00A0139600310F684C1BCA840508020B496E7374696E637420325308496E7374696E6374023253000004B8"
        ))
            == bytes("00022C04A0139623310F684C1BCA840508020B496E7374696E637420325308496E7374696E6374023253010304B800"))
    }

    @Test(arguments: [
        [0, 0, 0, 0] as [UInt8],
        [0, 0x31, 0x32, 0x33, 0x34, 0x35] as [UInt8],
        [0, 0x31, 0x32, 0x33, 0x34, 0x35, 0] as [UInt8],
        [0x31, 0x32, 0x33, 0x34, 0x35, 0, 0x36, 0x37, 0x38, 0x39] as [UInt8],
        [0, 0x31, 0x32, 0x33, 0x34, 0x35, 0, 0x36, 0x37, 0x38, 0x39, 0] as [UInt8],
        [1, 0, 0] as [UInt8],
        [1] as [UInt8],
    ])
    func roundTripsPayload(payload: [UInt8]) {
        let codec = CobsCoDec()
        codec.receivedBytes(CobsCoDec.encode(payload))
        #expect(codec.retrieveMessage() == payload)
    }

    @Test
    func roundTripsLongPayloadSequence() {
        var payload = [UInt8](1...127)
        payload += Array((128...255).reversed())
        payload.append(0)

        let codec = CobsCoDec()
        codec.receivedBytes(CobsCoDec.encode(payload))
        #expect(codec.retrieveMessage() == payload)
    }

    @Test
    func roundTripsOversizedBlocks() {
        var payload = [UInt8](repeating: 0xAB, count: 0x2FD)
        payload.append(0)

        let codec = CobsCoDec()
        codec.receivedBytes(CobsCoDec.encode(payload))
        #expect(codec.retrieveMessage() == payload)
    }

    @Test
    func discardsFrameWithoutLeadingZero() {
        let codec = CobsCoDec()
        codec.receivedBytes(bytes("74023253010304B800"))
        #expect(codec.retrieveMessage() == nil)
        codec.receivedBytes(bytes(
            "00022C04A0139623310F684C1BCA840508020B496E7374696E637420325308496E7374696E6374023253010304B800"
        ))
        #expect(codec.retrieveMessage() == bytes(
            "2C00A0139600310F684C1BCA840508020B496E7374696E637420325308496E7374696E6374023253000004B8"
        ))
    }

    @Test
    func discardsTruncatedFrame() {
        let codec = CobsCoDec()
        codec.receivedBytes(bytes("00FF05010203040500"))
        #expect(codec.retrieveMessage() == nil)
        codec.receivedBytes(bytes(
            "00022C04A0139623310F684C1BCA840508020B496E7374696E637420325308496E7374696E6374023253010304B800"
        ))
        #expect(codec.retrieveMessage() == bytes(
            "2C00A0139600310F684C1BCA840508020B496E7374696E637420325308496E7374696E6374023253000004B8"
        ))
    }

    @Test
    func decodesBackToBackFramesInSingleDelivery() {
        let codec = CobsCoDec()
        let frame = bytes(
            "00022C04A0139623310F684C1BCA840508020B496E7374696E637420325308496E7374696E6374023253010304B800"
        )
        let message = bytes(
            "2C00A0139600310F684C1BCA840508020B496E7374696E637420325308496E7374696E6374023253000004B8"
        )
        codec.receivedBytes(frame + frame)
        #expect(codec.retrieveMessage() == message)
        #expect(codec.retrieveMessage() == message)
        #expect(codec.retrieveMessage() == nil)
    }

    @Test
    func decodesThreeCoalescedFrames() {
        let codec = CobsCoDec()
        let frame = bytes(
            "00022C04A0139623310F684C1BCA840508020B496E7374696E637420325308496E7374696E6374023253010304B800"
        )
        let message = bytes(
            "2C00A0139600310F684C1BCA840508020B496E7374696E637420325308496E7374696E6374023253000004B8"
        )
        codec.receivedBytes(frame + frame + frame)
        #expect(codec.retrieveMessage() == message)
        #expect(codec.retrieveMessage() == message)
        #expect(codec.retrieveMessage() == message)
        #expect(codec.retrieveMessage() == nil)
    }

    @Test
    func resynchronizesAfterLostFrameStart() {
        let codec = CobsCoDec()
        codec.receivedBytes(bytes("00022C04A0139623310F684C1BCA840508020B"))
        codec.receivedBytes(bytes("74023253010304B800"))
        #expect(codec.retrieveMessage() == nil)
        codec.receivedBytes(bytes(
            "00022C04A0139623310F684C1BCA840508020B496E7374696E637420325308496E7374696E6374023253010304B800"
        ))
        #expect(codec.retrieveMessage() == bytes(
            "2C00A0139600310F684C1BCA840508020B496E7374696E637420325308496E7374696E6374023253000004B8"
        ))
    }

    @Test
    func roundTripsSplitDeliveries() {
        let payloads: [[UInt8]] = [
            [0x2C, 0x00, 0xA0, 0x13, 0x96],
            [0x00],
            [UInt8](0...255),
            [0x11, 0x22, 0x00, 0x33],
        ]
        let stream = payloads.map { CobsCoDec.encode($0) }.reduce([], +)

        for split in stride(from: 1, to: stream.count, by: 37) {
            let codec = CobsCoDec()
            codec.receivedBytes(Array(stream[..<split]))
            codec.receivedBytes(Array(stream[split...]))
            #expect([codec.retrieveMessage(), codec.retrieveMessage(), codec.retrieveMessage(), codec.retrieveMessage()]
                == payloads)
        }
    }

    @Test
    func resetsDecoderOnOversizedAccumulation() {
        let codec = CobsCoDec(bufferSize: 64)
        codec.receivedBytes([UInt8](repeating: 0x11, count: 100))
        #expect(codec.retrieveMessage() == nil)
        codec.receivedBytes(bytes(
            "00022C04A0139623310F684C1BCA840508020B496E7374696E637420325308496E7374696E6374023253010304B800"
        ))
        #expect(codec.retrieveMessage() == bytes(
            "2C00A0139600310F684C1BCA840508020B496E7374696E637420325308496E7374696E6374023253000004B8"
        ))
    }
}
