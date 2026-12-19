import Combine
import Foundation
import GarminCore
import GarminProtobuf
import Testing
@testable import GarminSyncIos

@MainActor
struct GarminFileSyncServiceTests {
    @Test
    func requestFileListDoesNotCrashWithoutCommunicator() {
        let repository = BLEGarminRepository(createCentral: false)
        let service = GarminFileSyncService(bleRepository: repository)

        service.requestFileList()

        #expect(service.syncStateSubject.value == .idle)
    }

    @Test
    func resetClearsState() {
        let repository = BLEGarminRepository(createCentral: false)
        let service = GarminFileSyncService(bleRepository: repository)
        service.requestFileList()

        service.reset()

        #expect(service.syncStateSubject.value == .idle)
        #expect(service.discoveredFilesSubject.value.isEmpty)
        #expect(service.downloadProgressSubject.value == nil)
    }

    @Test
    func requestFileListTriggersHealthKitAuthOnce() async {
        let repository = BLEGarminRepository(createCentral: false)
        let healthKit = StubHealthKitRepository()
        let service = GarminFileSyncService(bleRepository: repository)
        service.healthKitRepository = healthKit

        service.requestFileList()
        service.requestFileList()

        try? await Task.sleep(nanoseconds: 100_000_000)

        #expect(healthKit.requestAuthorizationCallCount == 1)
    }

    @Test
    func handleGFIDPacketIgnoresInvalidPackets() {
        let repository = BLEGarminRepository(createCentral: false)
        let service = GarminFileSyncService(bleRepository: repository)

        service.handleGFIDPacket([0x00, 0x01, 0x02])

        #expect(service.syncStateSubject.value == .idle)
    }

    @Test
    func discoveredFilesPublisherEmits() {
        let repository = BLEGarminRepository(createCentral: false)
        let service = GarminFileSyncService(bleRepository: repository)
        var received: [GarminSyncFile] = []
        var cancellable: AnyCancellable?
        cancellable = service.discoveredFiles.sink { files in
            received = files
        }

        service.discoveredFilesSubject.send([GarminSyncFile(name: "test")])

        #expect(received.count == 1)
        #expect(received.first?.name == "test")
        cancellable?.cancel()
    }
}
