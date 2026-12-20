/*  Copyright (C) 2024-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Foundation
import Testing
@testable import GarminCore

@Suite("Realtime metrics session")
struct RealtimeMetricsSessionTests {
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

    private func closeHandleResponsePacket(_ service: CommunicatorService, handle: UInt8) -> [UInt8] {
        var writer = MessageWriter()
        writer.writeByte(HandleRequestType.closeHandleResp.rawValue)
        writer.writeLong(HandleManagementMessage.clientID)
        writer.writeShort(service.rawValue)
        writer.writeByte(handle)
        writer.writeByte(0)
        return [0x00] + writer.bytes
    }

    private func closeAllResponsePacket() -> [UInt8] {
        [0x00, HandleRequestType.closeAllResp.rawValue] + clientIDBytes
    }

    private func makeSession() -> (RealtimeMetricsSession, CommunicatorV2, CommunicatorTransportMock) {
        let transport = CommunicatorTransportMock()
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        communicator.didReceive(from: receive, closeAllResponsePacket())
        let session = RealtimeMetricsSession(communicator: communicator)
        return (session, communicator, transport)
    }

    private func answerRegistrations(
        _ communicator: CommunicatorV2,
        handles: [CommunicatorService: UInt8] = [
            .realtimeHeartRate: 6,
            .realtimeSteps: 7,
            .realtimeCalories: 8,
            .realtimeFloors: 9,
            .realtimeBodyBattery: 10,
        ],
        excluding excluded: [CommunicatorService] = []
    ) {
        for (service, handle) in handles where !excluded.contains(service) {
            communicator.didReceive(from: receive, registerResponsePacket(service, handle: handle))
        }
    }

    @Test
    func startRegistersFiveMetricServices() {
        let (session, _, transport) = makeSession()
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()

        session.start()

        #expect(transport.writeDataUInt8VoidReceivedInvocations == [
            HandleManagementMessage.registerService(.realtimeHeartRate, reliable: false),
            HandleManagementMessage.registerService(.realtimeSteps, reliable: false),
            HandleManagementMessage.registerService(.realtimeCalories, reliable: false),
            HandleManagementMessage.registerService(.realtimeFloors, reliable: false),
            HandleManagementMessage.registerService(.realtimeBodyBattery, reliable: false),
        ])
        #expect(session.isActive)
    }

    @Test
    func startTwiceRegistersOnlyOnce() {
        let (session, _, transport) = makeSession()
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()

        session.start()
        session.start()

        #expect(transport.writeDataUInt8VoidReceivedInvocations.count == 5)
    }

    @Test
    func payloadsRouteToMergedSnapshot() {
        let (session, communicator, transport) = makeSession()
        var snapshots: [RealtimeMetricsSnapshot] = []
        session.onSnapshot = { snapshots.append($0) }
        session.start()
        answerRegistrations(communicator)
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()

        communicator.didReceive(from: receive, [6, 0x00, 72, 60])
        communicator.didReceive(from: receive, [7, 0xD2, 0x04, 0x00, 0x00, 0x10, 0x27, 0x00, 0x00])
        communicator.didReceive(from: receive, [10, 85])

        #expect(snapshots.count == 3)
        #expect(snapshots.last == RealtimeMetricsSnapshot(
            heartRate: RealtimeHeartRateSample(heartRate: 72, restingHeartRate: 60),
            steps: RealtimeStepsSample(steps: 1234, dailyGoal: 10000),
            bodyBattery: RealtimeBodyBatterySample(level: 85)
        ))
    }

    @Test
    func truncatedPayloadDoesNotPublish() {
        let (session, communicator, _) = makeSession()
        var snapshots: [RealtimeMetricsSnapshot] = []
        session.onSnapshot = { snapshots.append($0) }
        session.start()
        answerRegistrations(communicator)

        communicator.didReceive(from: receive, [6, 0x00, 72])

        #expect(snapshots.isEmpty)
    }

    @Test
    func stopClosesAllFiveServices() {
        let (session, communicator, transport) = makeSession()
        session.start()
        answerRegistrations(communicator)
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()

        session.stop()

        let expected: Set<[UInt8]> = [
            HandleManagementMessage.closeService(.realtimeHeartRate, handle: 6),
            HandleManagementMessage.closeService(.realtimeSteps, handle: 7),
            HandleManagementMessage.closeService(.realtimeCalories, handle: 8),
            HandleManagementMessage.closeService(.realtimeFloors, handle: 9),
            HandleManagementMessage.closeService(.realtimeBodyBattery, handle: 10),
        ]
        #expect(Set(transport.writeDataUInt8VoidReceivedInvocations) == expected)
        #expect(!session.isActive)
    }

    @Test
    func stopBeforeRegistrationResponseClosesOnConnect() {
        let (session, communicator, transport) = makeSession()
        session.start()
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()

        session.stop()
        communicator.didReceive(from: receive, registerResponsePacket(.realtimeHeartRate, handle: 6))

        #expect(transport.writeDataUInt8VoidReceivedInvocations == [HandleManagementMessage.closeService(
            .realtimeHeartRate,
            handle: 6
        )])
    }

    @Test
    func watchCloseEndsSessionAndClosesRemainingServices() {
        let (session, communicator, transport) = makeSession()
        var snapshots: [RealtimeMetricsSnapshot] = []
        var endedCount = 0
        session.onSnapshot = { snapshots.append($0) }
        session.onEnded = { endedCount += 1 }
        session.start()
        answerRegistrations(communicator)
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()

        communicator.didReceive(from: receive, closeHandleResponsePacket(.realtimeHeartRate, handle: 6))

        #expect(endedCount == 1)
        #expect(!session.isActive)
        let remaining: Set<[UInt8]> = [
            HandleManagementMessage.closeService(.realtimeSteps, handle: 7),
            HandleManagementMessage.closeService(.realtimeCalories, handle: 8),
            HandleManagementMessage.closeService(.realtimeFloors, handle: 9),
            HandleManagementMessage.closeService(.realtimeBodyBattery, handle: 10),
        ]
        #expect(Set(transport.writeDataUInt8VoidReceivedInvocations) == remaining)

        communicator.didReceive(from: receive, [7, 0xD2, 0x04, 0x00, 0x00, 0x10, 0x27, 0x00, 0x00])
        #expect(snapshots.isEmpty)
        #expect(endedCount == 1)
    }

    @Test
    func closeAllEndsSessionOnce() {
        let (session, communicator, _) = makeSession()
        var endedCount = 0
        session.onEnded = { endedCount += 1 }
        session.start()
        answerRegistrations(communicator)

        communicator.didReceive(from: receive, closeAllResponsePacket())

        #expect(endedCount == 1)
        #expect(!session.isActive)
    }

    @Test
    func userStopDoesNotReportEnded() {
        let (session, communicator, _) = makeSession()
        var endedCount = 0
        session.onEnded = { endedCount += 1 }
        session.start()
        answerRegistrations(communicator)

        session.stop()
        communicator.didReceive(from: receive, closeHandleResponsePacket(.realtimeSteps, handle: 7))

        #expect(endedCount == 0)
    }

    @Test
    func rejectedRegistrationMarksServiceUnsupportedWithoutEndingSession() {
        let (session, communicator, _) = makeSession()
        var endedCount = 0
        var supportChanges: [Set<CommunicatorService>] = []
        var snapshots: [RealtimeMetricsSnapshot] = []
        session.onEnded = { endedCount += 1 }
        session.onSupportChanged = { supportChanges.append($0) }
        session.onSnapshot = { snapshots.append($0) }
        session.start()

        answerRegistrations(communicator, excluding: [.realtimeFloors])
        communicator.didReceive(from: receive, registerResponsePacket(.realtimeFloors, status: 1, handle: 9))

        #expect(session.isActive)
        #expect(endedCount == 0)
        #expect(session.unsupportedServices == [.realtimeFloors])
        #expect(supportChanges == [[.realtimeFloors]])

        // The remaining services keep delivering samples.
        communicator.didReceive(from: receive, [6, 0x00, 72, 60])
        #expect(snapshots.count == 1)
        #expect(snapshots.last?.heartRate == RealtimeHeartRateSample(heartRate: 72, restingHeartRate: 60))
    }

    @Test
    func multipleRejectionsAccumulateUnsupportedServices() {
        let (session, communicator, _) = makeSession()
        var supportChanges: [Set<CommunicatorService>] = []
        session.onSupportChanged = { supportChanges.append($0) }
        session.start()

        answerRegistrations(communicator, excluding: [.realtimeFloors, .realtimeBodyBattery])
        communicator.didReceive(from: receive, registerResponsePacket(.realtimeFloors, status: 1, handle: 9))
        communicator.didReceive(from: receive, registerResponsePacket(.realtimeBodyBattery, status: 2, handle: 10))

        #expect(session.isActive)
        #expect(session.unsupportedServices == [.realtimeFloors, .realtimeBodyBattery])
        #expect(supportChanges == [
            [.realtimeFloors],
            [.realtimeFloors, .realtimeBodyBattery],
        ])
    }
}
