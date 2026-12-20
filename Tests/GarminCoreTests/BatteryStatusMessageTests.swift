/*  Copyright (C) 2024-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Testing
@testable import GarminCore

@Suite("Battery status message")
struct BatteryStatusMessageTests {
    private func batteryPacket(wireStatus: UInt8 = 0x10, voltageByte: UInt8 = 0xEA, percent: UInt8 = 0x55) -> [UInt8] {
        GFDIEnvelope.build(
            messageType: GarminMessageId.batteryStatus.rawValue,
            body: [wireStatus, voltageByte, percent]
        )
    }

    @Test
    func parsesWireStatusVoltageAndPercent() throws {
        let message = try GFDIParser.parseIncoming(batteryPacket())
        let status = try #require(message as? BatteryStatusMessage)
        #expect(status.garminMessage == .batteryStatus)
        #expect(status.wireStatus == 0x10)
        #expect(status.voltage == 2.34)
        #expect(status.percent == 85)
        #expect(status.statusDescription == "good")
    }

    @Test
    func statusDescriptionMapping() {
        func status(for wireStatus: UInt8) -> BatteryStatusMessage {
            BatteryStatusMessage(garminMessage: .batteryStatus, wireStatus: wireStatus, voltage: 3.7, percent: 50)
        }
        #expect(status(for: 0x10).statusDescription == "good")
        #expect(status(for: 0x20).statusDescription == "ok")
        #expect(status(for: 0x30).statusDescription == "low")
        #expect(status(for: 0x40).statusDescription == "critical")
        #expect(status(for: 0x50).statusDescription == "new")
        #expect(status(for: 0x70).statusDescription == "invalid")
        #expect(status(for: 0x00).statusDescription == "0")
    }

    @Test
    func acknowledgesIncomingMessage() throws {
        let message = try GFDIParser.parseIncoming(batteryPacket())
        #expect(message.ackBytestream != nil)
    }

    @Test
    func truncatedBodyYieldsUnhandledMessage() throws {
        let packet = GFDIEnvelope.build(messageType: GarminMessageId.batteryStatus.rawValue, body: [0x10])
        let message = try GFDIParser.parseIncoming(packet)
        #expect(message is UnhandledMessage)
    }

    @Test
    func handlerForwardsBatteryStatus() throws {
        let handler = BatteryStatusHandler()
        var received: BatteryStatusMessage?
        handler.onBatteryStatus = { received = $0 }
        let message = try GFDIParser.parseIncoming(batteryPacket())

        #expect(handler.handle(message) == nil)
        #expect(received?.percent == 85)
        #expect(received?.voltage == 2.34)
    }

    @Test
    func handlerIgnoresOtherMessages() {
        let handler = BatteryStatusHandler()
        var called = false
        handler.onBatteryStatus = { _ in called = true }

        #expect(handler.handle(UnhandledMessage(rawMessageType: 4999)) == nil)
        #expect(!called)
    }
}
