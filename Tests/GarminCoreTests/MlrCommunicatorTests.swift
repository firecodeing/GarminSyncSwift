/*  Copyright (C) 2025-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Foundation
import Testing
@testable import GarminCore

/// Manual scheduler for the MLR protocol timers: the tests decide when the
/// ack and retransmission timers fire.
private final class ManualScheduler: MlrScheduler {
    private struct Scheduled {
        let action: () -> Void
        var cancelled = false
    }

    private var scheduled: [Scheduled] = []
    private var nextIndex = 0

    func schedule(afterMilliseconds delayMs: Int, action: @escaping () -> Void) -> () -> Void {
        scheduled.append(Scheduled(action: action))
        let index = scheduled.count - 1
        return { [weak self] in
            self?.scheduled[index].cancelled = true
        }
    }

    /// Fires the earliest timer that has not been cancelled yet.
    func fireNext() {
        while nextIndex < scheduled.count {
            let entry = scheduled[nextIndex]
            nextIndex += 1
            if !entry.cancelled {
                entry.action()
                return
            }
        }
    }

    /// True when at least one scheduled timer was cancelled before firing.
    var hasCancelled: Bool {
        scheduled.contains { $0.cancelled }
    }
}

/// Collects the packets the communicator sends and the data it delivers.
private final class PacketLog {
    var sent: [[UInt8]] = []
    var received: [[UInt8]] = []
}

@Suite("MLR communicator")
struct MlrCommunicatorTests {
    /// Header byte 0 for handle 2: MLR flag | handle << 4 | reqNum >> 2.
    private func header0(handle: UInt8 = 2, reqNum: UInt8) -> UInt8 {
        MlrCommunicator.mlrFlagMask
            | ((handle & 0x07) << MlrCommunicator.handleShift)
            | ((reqNum >> 2) & MlrCommunicator.reqNumMask)
    }

    private func makeCommunicator(
        handle: UInt8 = 2,
        maxPacketSize: Int,
        log: PacketLog,
        scheduler: ManualScheduler
    ) -> MlrCommunicator {
        MlrCommunicator(
            handle: handle,
            maxPacketSize: maxPacketSize,
            sendPacket: { log.sent.append($0) },
            onDataReceived: { log.received.append($0) },
            scheduler: scheduler
        )
    }

    @Test
    func sentMessageIsFramedWithHandleAndSequence() {
        let log = PacketLog()
        let scheduler = ManualScheduler()
        let communicator = makeCommunicator(maxPacketSize: 20, log: log, scheduler: scheduler)

        communicator.sendMessage([0x01, 0x02, 0x03])

        // Header: MLR flag | handle 2 << 4 | reqNum 0, second byte seq 0.
        #expect(log.sent.count == 1)
        #expect(log.sent[0] == [0xA0, 0x00, 0x01, 0x02, 0x03])
        #expect(log.received.isEmpty)
    }

    @Test
    func largeMessageIsFragmentedInOrder() {
        let log = PacketLog()
        let scheduler = ManualScheduler()
        let communicator = makeCommunicator(maxPacketSize: 10, log: log, scheduler: scheduler)

        communicator.sendMessage([UInt8](0x00..<0x12))

        // 18 bytes with 8-byte fragments (maxPacketSize - 2).
        #expect(log.sent.count == 3)
        #expect(log.sent[0] == [0xA0, 0x00] + [UInt8](0x00..<0x08))
        #expect(log.sent[1] == [0xA0, 0x01] + [UInt8](0x08..<0x10))
        #expect(log.sent[2] == [0xA0, 0x02] + [UInt8](0x10..<0x12))
    }

    @Test
    func inSequencePacketsDeliverPayloadAndAckAfterThreshold() {
        let log = PacketLog()
        let scheduler = ManualScheduler()
        let communicator = makeCommunicator(maxPacketSize: 20, log: log, scheduler: scheduler)

        for seq in 0..<5 {
            communicator.onPacketReceived([header0(reqNum: 0), UInt8(seq), 0xAA, UInt8(0xF0 + seq)])
        }

        #expect(log.received.count == 5)
        #expect(log.received[0] == [0xAA, 0xF0])
        // Five received packets cross the ack trigger threshold: an ACK-only
        // packet acknowledging reqNum 5 is sent immediately.
        #expect(log.sent.count == 1)
        #expect(log.sent[0] == [header0(reqNum: 5), 0x40])
    }

    @Test
    func ackTimerSendsAckOnTimeout() {
        let log = PacketLog()
        let scheduler = ManualScheduler()
        let communicator = makeCommunicator(maxPacketSize: 20, log: log, scheduler: scheduler)

        communicator.onPacketReceived([header0(reqNum: 0), 0x00, 0xAA])
        #expect(log.sent.isEmpty)

        scheduler.fireNext()

        #expect(log.sent.count == 1)
        #expect(log.sent[0] == [header0(reqNum: 1), 0x40])
    }

    @Test
    func outOfSequencePacketIsNotDeliveredAndIsReAcked() {
        let log = PacketLog()
        let scheduler = ManualScheduler()
        let communicator = makeCommunicator(maxPacketSize: 20, log: log, scheduler: scheduler)

        communicator.onPacketReceived([header0(reqNum: 0), 0x03, 0xAA])

        #expect(log.received.isEmpty)
        // The expected sequence (0) is re-acked.
        #expect(log.sent.count == 1)
        #expect(log.sent[0] == [header0(reqNum: 0), 0x00])
    }

    @Test
    func ackExpiresSentFragmentsAndNotifiesListener() {
        let log = PacketLog()
        let scheduler = ManualScheduler()
        let communicator = makeCommunicator(maxPacketSize: 20, log: log, scheduler: scheduler)
        var ackedEvents: [(bytes: Int, allAcked: Bool)] = []
        communicator.setAckListener { bytes, allAcked in
            ackedEvents.append((bytes, allAcked))
        }

        communicator.sendMessage([0x01, 0x02, 0x03])
        communicator.sendMessage([0x04, 0x05])

        // Acknowledge both fragments: reqNum 2 rides the header bits.
        communicator.onPacketReceived([header0(reqNum: 2), 0x80])

        #expect(ackedEvents.count == 1)
        #expect(ackedEvents[0].bytes == 5)
        #expect(ackedEvents[0].allAcked)

        // The retransmission timer started when the first packet was sent is
        // cancelled by the ack.
        #expect(scheduler.hasCancelled)
    }

    @Test
    func retransmissionTimeoutResendsUnackedFragmentsWithOriginalReqNum() {
        let log = PacketLog()
        let scheduler = ManualScheduler()
        let communicator = makeCommunicator(maxPacketSize: 20, log: log, scheduler: scheduler)

        communicator.sendMessage([0x01, 0x02, 0x03])
        #expect(log.sent.count == 1)

        scheduler.fireNext()

        // The same fragment is re-sent with its original reqNum and seqNum.
        #expect(log.sent.count == 2)
        #expect(log.sent[1] == [0xA0, 0x00, 0x01, 0x02, 0x03])
    }

    @Test
    func closedCommunicatorSendsNothing() {
        let log = PacketLog()
        let scheduler = ManualScheduler()
        let communicator = makeCommunicator(maxPacketSize: 20, log: log, scheduler: scheduler)

        communicator.sendMessage([0x01])
        communicator.close()
        log.sent.removeAll()

        communicator.sendMessage([0x02])
        communicator.onPacketReceived([header0(reqNum: 0), 0x00, 0xAA])

        // In-sequence data is still delivered to the receiver (Android parity),
        // but the closed communicator sends nothing: no ack, no retransmission.
        #expect(log.sent.isEmpty)
        #expect(log.received.count == 1)
        #expect(log.received[0] == [0xAA])
    }
}
