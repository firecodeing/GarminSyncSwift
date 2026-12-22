/*  Copyright (C) 2024-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Foundation
import Testing
@testable import GarminCore

@Suite("Garmin ML characteristics")
struct GarminMLCharacteristicsTests {
    private let receiveUUIDs = [
        "6A4E2810-667B-11E3-949A-0800200C9A66",
        "6A4E2811-667B-11E3-949A-0800200C9A66",
        "6A4E2812-667B-11E3-949A-0800200C9A66",
        "6A4E2813-667B-11E3-949A-0800200C9A66",
        "6A4E2814-667B-11E3-949A-0800200C9A66",
    ]
    private let transmitUUIDs = [
        "6A4E2820-667B-11E3-949A-0800200C9A66",
        "6A4E2821-667B-11E3-949A-0800200C9A66",
        "6A4E2822-667B-11E3-949A-0800200C9A66",
        "6A4E2823-667B-11E3-949A-0800200C9A66",
        "6A4E2824-667B-11E3-949A-0800200C9A66",
    ]

    @Test
    func canonicalUUIDs() {
        #expect(GarminML.service.uuidString == "6A4E2800-667B-11E3-949A-0800200C9A66")
        #expect(GarminML.receiveCharacteristics.map { $0.uuidString } == receiveUUIDs)
        #expect(GarminML.transmitCharacteristics.map { $0.uuidString } == transmitUUIDs)
    }

    @Test
    func selectsFirstMatchingPair() {
        let discovered = DiscoveredMLCharacteristics(
            notifiable: [UUID(uuidString: receiveUUIDs[0])!, UUID(uuidString: receiveUUIDs[1])!],
            writable: [UUID(uuidString: transmitUUIDs[0])!, UUID(uuidString: transmitUUIDs[1])!]
        )
        let pair = discovered.selectPair()
        #expect(pair?.receive == UUID(uuidString: receiveUUIDs[0]))
        #expect(pair?.transmit == UUID(uuidString: transmitUUIDs[0]))
    }

    @Test
    func selectsPairWithoutGap() {
        let discovered = DiscoveredMLCharacteristics(
            notifiable: [UUID(uuidString: receiveUUIDs[2])!],
            writable: [UUID(uuidString: transmitUUIDs[2])!]
        )
        let pair = discovered.selectPair()
        #expect(pair?.receive == UUID(uuidString: receiveUUIDs[2]))
        #expect(pair?.transmit == UUID(uuidString: transmitUUIDs[2]))
    }

    @Test
    func fallsBackToSingleBidirectionalCharacteristic() {
        let selected = UUID(uuidString: receiveUUIDs[3])!
        let discovered = DiscoveredMLCharacteristics(notifiable: [selected], writable: [selected])
        let pair = discovered.selectPair()
        #expect(pair?.receive == selected)
        #expect(pair?.transmit == selected)
    }

    @Test
    func returnsNilWhenNoUsableCharacteristic() {
        let receive = UUID(uuidString: receiveUUIDs[0])!
        let unrelated = UUID()
        #expect(DiscoveredMLCharacteristics(notifiable: [receive], writable: [unrelated]).selectPair() == nil)
        #expect(DiscoveredMLCharacteristics(notifiable: [], writable: []).selectPair() == nil)
    }

    /// Replicates Gadgetbridge's CommunicatorV2Test
    /// pairedCharacteristicsTakePriorityOverEarlierBidirectionalCharacteristic:
    /// a paired receive/transmit pair wins over an earlier bidirectional
    /// characteristic.
    @Test
    func pairedCharactersTakePriorityOverBidirectionalFallback() {
        let bidirectional = UUID(uuidString: receiveUUIDs[0])!
        let pairedReceive = UUID(uuidString: receiveUUIDs[1])!
        let pairedTransmit = UUID(uuidString: transmitUUIDs[1])!
        let discovered = DiscoveredMLCharacteristics(
            notifiable: [bidirectional, pairedReceive],
            writable: [bidirectional, pairedTransmit]
        )
        let pair = discovered.selectPair()
        #expect(pair?.receive == pairedReceive)
        #expect(pair?.transmit == pairedTransmit)
    }

    /// Replicates Gadgetbridge's CommunicatorV2Test.skipsReceiveOnlyCharacteristic:
    /// a receive-only characteristic is skipped in favor of the later
    /// bidirectional one.
    @Test
    func skipsReceiveOnlyCharacteristic() {
        let receiveOnly = UUID(uuidString: receiveUUIDs[0])!
        let bidirectional = UUID(uuidString: receiveUUIDs[1])!
        let discovered = DiscoveredMLCharacteristics(
            notifiable: [receiveOnly, bidirectional],
            writable: [bidirectional]
        )
        let pair = discovered.selectPair()
        #expect(pair?.receive == bidirectional)
        #expect(pair?.transmit == bidirectional)
    }

    /// The write-only case of Gadgetbridge's CommunicatorV2Test
    /// writeOnlyCharacteristicAllowsV1Fallback yields no pair; the V1
    /// fallback those tests exercise is out of scope for the iOS port.
    @Test
    func returnsNilForWriteOnlyCharacteristic() {
        let writable = UUID(uuidString: transmitUUIDs[0])!
        let discovered = DiscoveredMLCharacteristics(notifiable: [], writable: [writable])
        #expect(discovered.selectPair() == nil)
    }
}
