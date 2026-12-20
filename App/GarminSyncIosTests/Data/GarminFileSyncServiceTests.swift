import Combine
import Foundation
import GarminProtobuf
import Testing
@testable import GarminCore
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
    func parseFailureLeavesItemUnsynced() async {
        let transport = StubCommunicatorTransport()
        let repository = BLEGarminRepository(createCentral: false)
        repository.communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        let service = GarminFileSyncService(bleRepository: repository)
        let handle: UInt32 = 42
        var item = GDI_Proto_FileAccess_ItemReference()
        var dataType = GDI_Proto_FileAccess_DataType()
        dataType.gdxmlString = "fit_type_4"
        item.dataType = dataType
        service.transferHandleToItem[handle] = item

        var events: [FileProcessingEvent] = []
        let cancellable = service.fileProcessingEvents.sink { events.append($0) }

        await service.processDownloadedFile(
            result: FileV2DownloadedData(transferHandle: handle, data: [0x00, 0x01, 0x02, 0x03], success: true),
            handle: handle
        )

        #expect(events.contains { event in
            if case .failed = event {
                return true
            }
            return false
        })
        #expect(transport.writtenData.isEmpty)
        cancellable.cancel()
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
