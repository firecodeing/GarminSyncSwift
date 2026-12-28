import Foundation
import Testing
import UIKit
@testable import Data
@testable import Domain
@testable import GarminCore

struct LiveMetricsServiceTests {
    private let receive = UUID(uuidString: "6A4E2810-667B-11E3-949A-0800200C9A66")!
    private let transmit = UUID(uuidString: "6A4E2820-667B-11E3-949A-0800200C9A66")!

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

    private struct Fixture {
        let service: LiveMetricsService
        let repository: BLEGarminRepository
        let transport: CommunicatorTransportMock
        let communicator: CommunicatorV2
    }

    /// Builds the queue-driven fixture: a repository with a real BLE
    /// delegate queue, a communicator over the transport mock wired as
    /// connected, and the live metrics service. The central's initial state
    /// callback is awaited first so a spontaneous non-connected state cannot
    /// clear the communicator wired below.
    private func makeFixture(wiresCommunicator: Bool = true) async -> Fixture {
        let transport = CommunicatorTransportMock()
        let repository = BLEGarminRepository()
        // The test simulator's CoreBluetooth XPC connection is invalid and
        // delivers spurious central state callbacks; each non-connected
        // state clears the repository's communicator. The fixtures drive
        // packets through the communicator directly, so the central's
        // delegate is silenced to keep the wired communicator stable.
        repository.central?.delegate = nil
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        // The communicator only dispatches incoming packets once it has
        // started with the discovered characteristics; the close-all it
        // writes is cleared so write assertions see only session traffic.
        await onBLEQueue(repository) {
            _ = communicator.start(
                discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit])
            )
        }
        transport.writeDataUInt8VoidReceivedInvocations.removeAll()
        if wiresCommunicator {
            repository.communicator = communicator
        }
        let service = LiveMetricsService(bleRepository: repository)
        return Fixture(service: service, repository: repository, transport: transport, communicator: communicator)
    }

    /// Runs `work` on the repository's BLE delegate queue — the confinement
    /// domain for the communicator and the metrics session.
    private func onBLEQueue<T: Sendable>(_ repository: BLEGarminRepository, _ work: @escaping () -> T) async -> T {
        guard let queue = repository.central?.delegateQueue else { return work() }
        return await withCheckedContinuation { continuation in
            queue.async(execute: DispatchWorkItem {
                continuation.resume(returning: work())
            })
        }
    }

    private func answerRegistrations(_ fixture: Fixture) async {
        let handles: [(CommunicatorService, UInt8)] = [
            (.realtimeHeartRate, 6),
            (.realtimeSteps, 7),
            (.realtimeCalories, 8),
            (.realtimeFloors, 9),
            (.realtimeBodyBattery, 10),
        ]
        await onBLEQueue(fixture.repository) {
            for (service, handle) in handles {
                fixture.communicator.didReceive(
                    from: receive,
                    registerResponsePacket(service, handle: handle)
                )
            }
        }
    }

    private func isActive(_ fixture: Fixture) async -> Bool? {
        await currentValue(of: fixture.service.isActive)
    }

    private func snapshot(_ fixture: Fixture) async -> LiveMetricsSnapshot? {
        let value = await currentValue(of: fixture.service.snapshot)
        return value ?? nil
    }

    @Test
    func startRequiresActiveConnection() async {
        let fixture = await makeFixture(wiresCommunicator: false)

        await fixture.service.start()

        #expect(await isActive(fixture) == false)
        #expect(fixture.transport.writeDataUInt8VoidReceivedInvocations.isEmpty)
    }

    @Test
    func startRegistersFiveMetricServices() async {
        let fixture = await makeFixture()

        await fixture.service.start()

        #expect(await isActive(fixture) == true)
        #expect(fixture.transport.writeDataUInt8VoidReceivedInvocations == [
            HandleManagementMessage.registerService(.realtimeHeartRate, reliable: false),
            HandleManagementMessage.registerService(.realtimeSteps, reliable: false),
            HandleManagementMessage.registerService(.realtimeCalories, reliable: false),
            HandleManagementMessage.registerService(.realtimeFloors, reliable: false),
            HandleManagementMessage.registerService(.realtimeBodyBattery, reliable: false),
        ])
    }

    @Test
    func snapshotIsPublishedWhenSamplesArrive() async {
        let fixture = await makeFixture()
        await fixture.service.start()
        await answerRegistrations(fixture)

        await onBLEQueue(fixture.repository) {
            fixture.communicator.didReceive(from: receive, [6, 0x00, 72, 60])
        }
        #expect(await waitUntil { (await snapshot(fixture))?.heartRate == 72 })

        // The samples inside the publish interval are throttled: the
        // published snapshot is unchanged until the trailing publish.
        await onBLEQueue(fixture.repository) {
            fixture.communicator.didReceive(from: receive, [7, 0xD2, 0x04, 0x00, 0x00, 0x10, 0x27, 0x00, 0x00])
            fixture.communicator.didReceive(from: receive, [10, 85])
        }
        #expect((await snapshot(fixture))?.steps == nil)

        // The trailing publish delivers the merged snapshot.
        #expect(
            await waitUntil(timeout: .seconds(5)) {
                let snapshot = await snapshot(fixture)
                return snapshot?.steps == 1234 && snapshot?.bodyBattery == 85
            }
        )
        let published = await snapshot(fixture)
        #expect(published?.heartRate == 72)
        #expect(published?.steps == 1234)
        #expect(published?.bodyBattery == 85)
    }

    @Test
    func stopClosesServicesAndClearsSnapshot() async {
        let fixture = await makeFixture()
        await fixture.service.start()
        await answerRegistrations(fixture)
        await onBLEQueue(fixture.repository) {
            fixture.communicator.didReceive(from: receive, [6, 0x00, 72, 60])
        }
        #expect(await waitUntil { (await snapshot(fixture))?.heartRate == 72 })
        fixture.transport.writeDataUInt8VoidReceivedInvocations.removeAll()

        await fixture.service.stop()

        #expect(await isActive(fixture) == false)
        #expect(await snapshot(fixture) == nil)
        let closes = Set(fixture.transport.writeDataUInt8VoidReceivedInvocations)
        #expect(closes.contains(HandleManagementMessage.closeService(.realtimeHeartRate, handle: 6)))
        #expect(closes.contains(HandleManagementMessage.closeService(.realtimeSteps, handle: 7)))
        #expect(closes.contains(HandleManagementMessage.closeService(.realtimeCalories, handle: 8)))
        #expect(closes.contains(HandleManagementMessage.closeService(.realtimeFloors, handle: 9)))
        #expect(closes.contains(HandleManagementMessage.closeService(.realtimeBodyBattery, handle: 10)))
    }

    @Test
    func noSnapshotsArriveAfterStop() async {
        let fixture = await makeFixture()
        await fixture.service.start()
        await answerRegistrations(fixture)
        await fixture.service.stop()

        await onBLEQueue(fixture.repository) {
            fixture.communicator.didReceive(from: receive, [6, 0x00, 72, 60])
        }
        try? await Task.sleep(for: .milliseconds(100))

        #expect(await snapshot(fixture) == nil)
        #expect(await isActive(fixture) == false)
    }

    @Test
    func autoStopOnDisconnect() async throws {
        let fixture = await makeFixture()
        await fixture.service.start()
        await answerRegistrations(fixture)
        #expect(await isActive(fixture) == true)

        // A Bluetooth power-off drives the connection state to
        // .disconnected, which stops the session through the repository
        // subscription.
        await onBLEQueue(fixture.repository) {
            if let central = fixture.repository.central {
                fixture.repository.garminCentral(central, didUpdateState: .poweredOff)
            }
        }

        #expect(await waitUntil { await isActive(fixture) == false })
        #expect(await snapshot(fixture) == nil)
    }

    @Test
    func autoStopOnBackground() async {
        let fixture = await makeFixture()
        await fixture.service.start()
        #expect(await isActive(fixture) == true)

        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)

        #expect(await waitUntil { await isActive(fixture) == false })
        #expect(await snapshot(fixture) == nil)
    }

    @Test
    func watchCloseEndsSession() async {
        let fixture = await makeFixture()
        await fixture.service.start()
        await answerRegistrations(fixture)
        #expect(await isActive(fixture) == true)

        await onBLEQueue(fixture.repository) {
            fixture.communicator.didReceive(
                from: receive,
                closeHandleResponsePacket(.realtimeHeartRate, handle: 6)
            )
        }

        #expect(await waitUntil { await isActive(fixture) == false })
        #expect(await snapshot(fixture) == nil)
    }

    @Test
    func rejectedRegistrationPublishesUnsupportedMetric() async {
        let fixture = await makeFixture()
        await fixture.service.start()

        await onBLEQueue(fixture.repository) {
            fixture.communicator.didReceive(
                from: receive, registerResponsePacket(.realtimeHeartRate, handle: 6)
            )
            fixture.communicator.didReceive(
                from: receive, registerResponsePacket(.realtimeSteps, handle: 7)
            )
            fixture.communicator.didReceive(
                from: receive, registerResponsePacket(.realtimeCalories, handle: 8)
            )
            fixture.communicator.didReceive(
                from: receive, registerResponsePacket(.realtimeBodyBattery, handle: 10)
            )
            fixture.communicator.didReceive(
                from: receive, registerResponsePacket(.realtimeFloors, status: 1, handle: 9)
            )
        }

        #expect(
            await waitUntil { await currentValue(of: fixture.service.unsupportedMetrics) == [.floors] }
        )
        #expect(await isActive(fixture) == true)
    }

    @Test
    func stopClearsUnsupportedMetrics() async {
        let fixture = await makeFixture()
        await fixture.service.start()

        await onBLEQueue(fixture.repository) {
            fixture.communicator.didReceive(
                from: receive, registerResponsePacket(.realtimeFloors, status: 1, handle: 9)
            )
        }
        #expect(
            await waitUntil { await currentValue(of: fixture.service.unsupportedMetrics) == [.floors] }
        )

        await fixture.service.stop()

        #expect(await currentValue(of: fixture.service.unsupportedMetrics)?.isEmpty ?? false)
    }
}
