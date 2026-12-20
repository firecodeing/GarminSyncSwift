import Foundation
import Testing
import UIKit
@testable import GarminCore
@testable import GarminSyncIos

@MainActor
struct LiveMetricsServiceTests {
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

    private func makeConnectedService() -> (
        LiveMetricsService, BLEGarminRepository, CommunicatorTransportMock, CommunicatorV2
    ) {
        let transport = CommunicatorTransportMock()
        let repository = BLEGarminRepository(createCentral: false)
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        repository.communicator = communicator
        repository.connectionStateSubject.send(.connected)
        let service = LiveMetricsService(bleRepository: repository)
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()
        return (service, repository, transport, communicator)
    }

    private func answerRegistrations(_ communicator: CommunicatorV2) {
        let handles: [(CommunicatorService, UInt8)] = [
            (.realtimeHeartRate, 6),
            (.realtimeSteps, 7),
            (.realtimeCalories, 8),
            (.realtimeFloors, 9),
            (.realtimeBodyBattery, 10),
        ]
        for (service, handle) in handles {
            communicator.didReceive(from: receive, registerResponsePacket(service, handle: handle))
        }
    }

    @Test
    func startRequiresActiveConnection() {
        let transport = CommunicatorTransportMock()
        let repository = BLEGarminRepository(createCentral: false)
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        repository.communicator = communicator
        let service = LiveMetricsService(bleRepository: repository)

        service.start()

        #expect(service.isActiveSubject.value == false)
        #expect(transport.writeDataUInt8VoidReceivedInvocations.isEmpty)
    }

    @Test
    func startRegistersFiveMetricServices() {
        let (service, _, transport, _) = makeConnectedService()

        service.start()

        #expect(service.isActiveSubject.value == true)
        #expect(transport.writeDataUInt8VoidReceivedInvocations == [
            HandleManagementMessage.registerService(.realtimeHeartRate, reliable: false),
            HandleManagementMessage.registerService(.realtimeSteps, reliable: false),
            HandleManagementMessage.registerService(.realtimeCalories, reliable: false),
            HandleManagementMessage.registerService(.realtimeFloors, reliable: false),
            HandleManagementMessage.registerService(.realtimeBodyBattery, reliable: false),
        ])
    }

    @Test
    func snapshotIsPublishedWhenSamplesArrive() async {
        let (service, _, _, communicator) = makeConnectedService()
        service.start()
        answerRegistrations(communicator)

        communicator.didReceive(from: receive, [6, 0x00, 72, 60])
        communicator.didReceive(from: receive, [7, 0xD2, 0x04, 0x00, 0x00, 0x10, 0x27, 0x00, 0x00])
        communicator.didReceive(from: receive, [10, 85])
        try? await Task.sleep(nanoseconds: 100_000_000)

        let snapshot = service.snapshotSubject.value
        #expect(snapshot?.heartRate == 72)
        #expect(snapshot?.steps == 1234)
        #expect(snapshot?.bodyBattery == 85)
    }

    @Test
    func stopClosesServicesAndClearsSnapshot() async {
        let (service, _, transport, communicator) = makeConnectedService()
        service.start()
        answerRegistrations(communicator)
        communicator.didReceive(from: receive, [6, 0x00, 72, 60])
        try? await Task.sleep(nanoseconds: 100_000_000)
        #expect(service.snapshotSubject.value?.heartRate == 72)
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()

        service.stop()

        #expect(service.isActiveSubject.value == false)
        #expect(service.snapshotSubject.value == nil)
        let closes = Set(transport.writeDataUInt8VoidReceivedInvocations)
        #expect(closes.contains(HandleManagementMessage.closeService(.realtimeHeartRate, handle: 6)))
        #expect(closes.contains(HandleManagementMessage.closeService(.realtimeSteps, handle: 7)))
        #expect(closes.contains(HandleManagementMessage.closeService(.realtimeCalories, handle: 8)))
        #expect(closes.contains(HandleManagementMessage.closeService(.realtimeFloors, handle: 9)))
        #expect(closes.contains(HandleManagementMessage.closeService(.realtimeBodyBattery, handle: 10)))
    }

    @Test
    func noSnapshotsArriveAfterStop() async {
        let (service, _, _, communicator) = makeConnectedService()
        service.start()
        answerRegistrations(communicator)
        service.stop()

        communicator.didReceive(from: receive, [6, 0x00, 72, 60])
        try? await Task.sleep(nanoseconds: 100_000_000)

        #expect(service.snapshotSubject.value == nil)
        #expect(service.isActiveSubject.value == false)
    }

    @Test
    func autoStopOnDisconnect() {
        let (service, repository, _, communicator) = makeConnectedService()
        service.start()
        answerRegistrations(communicator)
        #expect(service.isActiveSubject.value == true)

        repository.connectionStateSubject.send(.disconnected)

        #expect(service.isActiveSubject.value == false)
        #expect(service.snapshotSubject.value == nil)
    }

    @Test
    func autoStopOnBackground() async {
        let (service, _, _, _) = makeConnectedService()
        service.start()
        #expect(service.isActiveSubject.value == true)

        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        try? await Task.sleep(nanoseconds: 100_000_000)

        #expect(service.isActiveSubject.value == false)
        #expect(service.snapshotSubject.value == nil)
    }

    @Test
    func watchCloseEndsSession() async {
        let (service, _, _, communicator) = makeConnectedService()
        service.start()
        answerRegistrations(communicator)
        #expect(service.isActiveSubject.value == true)

        communicator.didReceive(from: receive, closeHandleResponsePacket(.realtimeHeartRate, handle: 6))
        try? await Task.sleep(nanoseconds: 100_000_000)

        #expect(service.isActiveSubject.value == false)
        #expect(service.snapshotSubject.value == nil)
    }

    @Test
    func rejectedRegistrationPublishesUnsupportedMetric() async {
        let (service, _, _, communicator) = makeConnectedService()
        service.start()

        communicator.didReceive(from: receive, registerResponsePacket(.realtimeHeartRate, handle: 6))
        communicator.didReceive(from: receive, registerResponsePacket(.realtimeSteps, handle: 7))
        communicator.didReceive(from: receive, registerResponsePacket(.realtimeCalories, handle: 8))
        communicator.didReceive(from: receive, registerResponsePacket(.realtimeBodyBattery, handle: 10))
        communicator.didReceive(from: receive, registerResponsePacket(.realtimeFloors, status: 1, handle: 9))
        try? await Task.sleep(nanoseconds: 100_000_000)

        #expect(service.unsupportedMetricsSubject.value == [.floors])
        #expect(service.isActiveSubject.value == true)
    }

    @Test
    func stopClearsUnsupportedMetrics() async {
        let (service, _, _, communicator) = makeConnectedService()
        service.start()

        communicator.didReceive(from: receive, registerResponsePacket(.realtimeFloors, status: 1, handle: 9))
        try? await Task.sleep(nanoseconds: 100_000_000)
        #expect(service.unsupportedMetricsSubject.value == [.floors])

        service.stop()

        #expect(service.unsupportedMetricsSubject.value == [])
    }
}
