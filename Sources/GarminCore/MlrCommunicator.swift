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
import OSLog

/// Schedules delayed protocol actions (the ack timer and the retransmission
/// timer). Production code uses a dispatch queue; tests drive a manual fake.
public protocol MlrScheduler: AnyObject {
    /// Schedules `action` to run after `delayMs` and returns a cancellation.
    func schedule(afterMilliseconds delayMs: Int, action: @escaping () -> Void) -> () -> Void
}

/// Production scheduler backed by a serial dispatch queue: every timer runs
/// on the communicator's own queue, so timer actions never race the protocol
/// state.
public final class DispatchQueueMlrScheduler: MlrScheduler {
    private let queue: DispatchQueue

    public init(queue: DispatchQueue) {
        self.queue = queue
    }

    public func schedule(afterMilliseconds delayMs: Int, action: @escaping () -> Void) -> () -> Void {
        let workItem = DispatchWorkItem(block: action)
        queue.asyncAfter(deadline: .now() + .milliseconds(delayMs), execute: workItem)
        return { workItem.cancel() }
    }
}

/// Swift port of Gadgetbridge's `MlrCommunicator` — the Multi-Link Reliable
/// protocol. Frames carry a two-byte header (MLR flag, 3-bit handle, request
/// and sequence numbers) instead of the plain-ML handle prefix, are
/// retransmitted until acknowledged, and the receiver acknowledges in-sequence
/// packets. Fragmentation, the ack trigger threshold, the retransmission
/// backoff and the unacked-window recovery mirror the reference behavior.
public final class MlrCommunicator {
    public static let mlrFlagMask: UInt8 = 0x80
    public static let handleMask: UInt8 = 0x70
    public static let handleShift: UInt8 = 4
    public static let reqNumMask: UInt8 = 0x0F
    public static let seqNumMask: UInt8 = 0x3F

    private static let maxSeqNum = 0x3F
    private static let initialMaxUnackedSend = 0x20
    private static let maxRetransmissionTimeoutMs = 20_000
    private static let initialRetransmissionTimeoutMs = 1_000
    private static let ackTimeoutMs = 20
    private static let ackTriggerThreshold = 5

    /// Called for each acknowledgement, with the number of data bytes it
    /// acknowledges and whether everything queued is now acknowledged.
    public typealias AckListener = (_ ackedBytes: Int, _ allAcked: Bool) -> Void
    public typealias PacketSender = (_ packet: [UInt8]) -> Void
    public typealias DataReceiver = (_ data: [UInt8]) -> Void

    private let logger = Logger(subsystem: "com.garminsync.GarminSyncIos", category: "mlr")
    private let handle: UInt8
    private let sendPacket: PacketSender
    private let onDataReceived: DataReceiver
    private let scheduler: MlrScheduler

    /// Serializes all protocol state: incoming packets, queued sends, timer
    /// callbacks and close all mutate the same counters and fragments.
    private let stateQueue = DispatchQueue(label: "com.garminsync.mlr", qos: .userInitiated)

    private var maxPacketSize: Int
    private var lastSendAck: UInt8 = 0x00
    private var nextSendSeq: UInt8 = 0x00
    private var nextRcvSeq: UInt8 = 0x00
    private var lastRcvAck: UInt8 = 0x00
    private var maxNumUnackedSend = MlrCommunicator.initialMaxUnackedSend
    private var retransmissionTimeoutMs = MlrCommunicator.initialRetransmissionTimeoutMs
    private var fragmentQueue: [Fragment] = []
    private var sentFragments: [Fragment?] = Array(repeating: nil, count: Int(MlrCommunicator.maxSeqNum) + 1)
    private var closed = false
    private var cancelAckTimer: (() -> Void)?
    private var cancelRetransmissionTimer: (() -> Void)?
    private var ackListener: AckListener?

    public init(
        handle: UInt8,
        maxPacketSize: Int,
        sendPacket: @escaping PacketSender,
        onDataReceived: @escaping DataReceiver,
        scheduler: MlrScheduler
    ) {
        self.handle = handle
        self.maxPacketSize = maxPacketSize
        self.sendPacket = sendPacket
        self.onDataReceived = onDataReceived
        self.scheduler = scheduler
    }

    public func setMaxPacketSize(_ maxPacketSize: Int) {
        stateQueue.sync {
            self.maxPacketSize = maxPacketSize
        }
    }

    public func setAckListener(_ listener: AckListener?) {
        stateQueue.sync {
            ackListener = listener
        }
    }

    /// Queues a message for reliable delivery, fragmenting it to the current
    /// packet size minus the two header bytes.
    public func sendMessage(_ message: [UInt8]) {
        guard !message.isEmpty else { return }
        stateQueue.sync {
            if closed {
                logger.warning("sendMessage: \(self.handle) attempted after close")
                return
            }
            let fragmentSize = maxPacketSize - 2
            if fragmentSize > 0, message.count > fragmentSize {
                var position = 0
                var index = 0
                while position < message.count {
                    let end = min(position + fragmentSize, message.count)
                    fragmentQueue.append(Fragment(data: Array(message[position..<end]), reqNum: 0, num: index))
                    index += 1
                    position = end
                }
            } else {
                fragmentQueue.append(Fragment(data: message, reqNum: 0, num: 0))
            }
            runProtocol()
        }
    }

    /// Feeds a raw BLE notification whose first byte carries the MLR flag.
    public func onPacketReceived(_ packet: [UInt8]) {
        guard packet.count >= 2 else {
            logger.warning("onPacketReceived: packet too short (\(packet.count))")
            return
        }
        let byte0 = packet[0]
        guard byte0 & Self.mlrFlagMask != 0 else {
            logger.error("onPacketReceived: non-MLR packet")
            return
        }
        let packetHandle = (byte0 & Self.handleMask) >> Self.handleShift
        let reqNum = UInt16((Int(byte0 & Self.reqNumMask) << 2) | (Int(packet[1] >> 6) & 0x03))
        let seqNum = packet[1] & Self.seqNumMask

        guard packetHandle == handle & 0x07 else {
            logger.error(
                "onPacketReceived: wrong handle, expected \(self.handle & 0x07), got \(packetHandle)"
            )
            return
        }
        let prefix = packet.prefix(4).map { String(format: "%02x", $0) }.joined()
        logger.debug(
            "mlr recv: reqNum=\(reqNum) seq=\(seqNum) len=\(packet.count) bytes=\(prefix, privacy: .public)"
        )

        var data: [UInt8]?
        stateQueue.sync {
            data = processPacket(reqNum: reqNum, seqNum: seqNum, packet: packet)
        }
        if let data {
            onDataReceived(data)
        }
        stateQueue.sync {
            if data != nil {
                scheduleAckIfNeeded()
            }
            runProtocol()
        }
    }

    /// Updates the ack and sequence state for a received packet; returns the
    /// payload when the packet is in sequence.
    private func processPacket(reqNum: UInt16, seqNum: UInt8, packet: [UInt8]) -> [UInt8]? {
        if reqNum != lastRcvAck {
            processAck(reqNum: reqNum)
        }
        guard packet.count > 2 else { return nil }
        guard seqNum == nextRcvSeq else {
            logger.warning(
                "onPacketReceived: out-of-sequence packet, expected \(self.nextRcvSeq), got \(seqNum)"
            )
            // The sender retransmits the correct sequence; re-ack the expected
            // one since the sender should not have sent this packet.
            sendAckPacket()
            return nil
        }
        let seqSpace = Int(Self.maxSeqNum) + 1
        nextRcvSeq = UInt8((Int(nextRcvSeq) + 1) % seqSpace)
        return Array(packet[2...])
    }

    private func processAck(reqNum: UInt16) {
        let seqSpace = Int(Self.maxSeqNum) + 1
        let numAcked = (Int(reqNum) - Int(lastRcvAck) + seqSpace) % seqSpace
        let numUnacked = (Int(nextSendSeq) - Int(lastRcvAck) + seqSpace) % seqSpace
        logger.debug(
            "processAck: reqNum \(reqNum) acked \(numAcked) unacked \(numUnacked) window [\(self.lastRcvAck)..\(reqNum)"
        )

        cancelRetransmissionTimer?()
        cancelRetransmissionTimer = nil

        var ackedBytes = 0
        var index = Int(lastRcvAck)
        while index != Int(reqNum) {
            if let fragment = sentFragments[index] {
                ackedBytes += fragment.data.count
            } else {
                logger.error("processAck: missing fragment at \(index)")
            }
            sentFragments[index] = nil
            index = (index + 1) % seqSpace
        }
        lastRcvAck = UInt8(reqNum)

        // Recover from a retransmission backoff.
        retransmissionTimeoutMs = Self.initialRetransmissionTimeoutMs
        maxNumUnackedSend = min(maxNumUnackedSend + numAcked, Self.initialMaxUnackedSend)

        if ackedBytes > 0 {
            ackListener?(ackedBytes, fragmentQueue.isEmpty && lastRcvAck == nextSendSeq)
        }

        if lastRcvAck != nextSendSeq {
            startRetransmissionTimer()
        }
    }

    private func scheduleAckIfNeeded() {
        cancelAckTimer?()
        cancelAckTimer = nil

        let seqSpace = Int(Self.maxSeqNum) + 1
        let numRcvdUnacked = (Int(nextRcvSeq) - Int(lastSendAck) + seqSpace) % seqSpace
        if numRcvdUnacked >= Self.ackTriggerThreshold {
            sendAckPacket()
        } else {
            let cancel = scheduler.schedule(afterMilliseconds: Self.ackTimeoutMs) { [weak self] in
                self?.stateQueue.sync {
                    self?.sendAckPacket()
                }
            }
            cancelAckTimer = cancel
        }
    }

    private func sendAckPacket() {
        guard !closed else {
            logger.warning("sendAckPacket: \(self.handle) attempted after close")
            return
        }
        cancelAckTimer?()
        cancelAckTimer = nil
        let packet = Self.packet(handle: handle, reqNum: nextRcvSeq, seqNum: 0, data: [])
        let ackHex = packet.map { String(format: "%02x", $0) }.joined()
        let handleHex = String(format: "%02x", handle)
        logger.log(
            "mlr sendAck: h=\(handleHex, privacy: .public) reqNum=\(self.nextRcvSeq) bytes=\(ackHex, privacy: .public)"
        )
        sendPacket(packet)
        lastSendAck = nextRcvSeq
    }

    private func runProtocol() {
        guard !closed else {
            logger.warning("runProtocol: \(self.handle) attempted after close")
            return
        }
        let seqSpace = Int(Self.maxSeqNum) + 1
        while !fragmentQueue.isEmpty {
            let numSentUnacked = (Int(nextSendSeq) - Int(lastRcvAck) + seqSpace) % seqSpace
            guard numSentUnacked < maxNumUnackedSend else { return }
            let fragment = fragmentQueue.removeFirst()
            let packet = Self.packet(handle: handle, reqNum: nextRcvSeq, seqNum: nextSendSeq, data: fragment.data)
            logger.debug("mlr send: reqNum=\(self.nextRcvSeq) seq=\(self.nextSendSeq) len=\(fragment.data.count)")
            sendPacket(packet)
            sentFragments[Int(nextSendSeq)] = Fragment(data: fragment.data, reqNum: nextRcvSeq, num: fragment.num)
            nextSendSeq = UInt8((Int(nextSendSeq) + 1) % seqSpace)

            if numSentUnacked == 0 {
                startRetransmissionTimer()
            }
        }
    }

    private static func packet(handle: UInt8, reqNum: UInt8, seqNum: UInt8, data: [UInt8]) -> [UInt8] {
        var packet = [UInt8](repeating: 0, count: 2 + data.count)
        packet[0] = mlrFlagMask | ((handle & 0x07) << handleShift) | ((reqNum >> 2) & reqNumMask)
        packet[1] = ((reqNum & 0x03) << 6) | (seqNum & seqNumMask)
        for (index, byte) in data.enumerated() {
            packet[2 + index] = byte
        }
        return packet
    }

    private func startRetransmissionTimer() {
        cancelRetransmissionTimer?()
        cancelRetransmissionTimer = nil
        let timeout = retransmissionTimeoutMs
        let cancel = scheduler.schedule(afterMilliseconds: timeout) { [weak self] in
            self?.stateQueue.sync {
                self?.onRetransmissionTimeout()
            }
        }
        cancelRetransmissionTimer = cancel
    }

    private func onRetransmissionTimeout() {
        guard !closed else {
            logger.warning("onRetransmissionTimeout: \(self.handle) attempted after close")
            return
        }
        retransmissionTimeoutMs = min(retransmissionTimeoutMs * 2, Self.maxRetransmissionTimeoutMs)
        maxNumUnackedSend = max(1, maxNumUnackedSend / 2)
        let seqSpace = Int(Self.maxSeqNum) + 1
        var index = Int(lastRcvAck)
        while index != Int(nextSendSeq) {
            if let fragment = sentFragments[index] {
                let packet = Self.packet(
                    handle: handle,
                    reqNum: fragment.reqNum,
                    seqNum: UInt8(index),
                    data: fragment.data
                )
                sendPacket(packet)
            } else {
                logger.error("onRetransmissionTimeout: missing fragment at \(index)")
            }
            index = (index + 1) % seqSpace
        }
        startRetransmissionTimer()
    }

    /// Stops the timers, drops queued fragments and ignores further sends.
    public func close() {
        stateQueue.sync {
            closed = true
            cancelAckTimer?()
            cancelAckTimer = nil
            cancelRetransmissionTimer?()
            cancelRetransmissionTimer = nil
            fragmentQueue.removeAll()
        }
    }

    private struct Fragment {
        let data: [UInt8]
        let reqNum: UInt8
        let num: Int
    }
}
